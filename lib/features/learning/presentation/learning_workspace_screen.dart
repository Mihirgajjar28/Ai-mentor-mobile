import 'dart:async';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/config/env_config.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/stitch_widgets.dart';
import '../../../../core/widgets/system_bars.dart';
import '../../../../l10n/safe_localizations.dart';
import '../../auth/models/user_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../courses/models/course_models.dart';
import '../../courses/providers/courses_provider.dart';
import '../../mentor/presentation/ai_mentor_chat_screen.dart';
import '../models/learning_models.dart';
import '../repositories/learning_repository.dart';

class LearningWorkspaceScreen extends ConsumerStatefulWidget {
  const LearningWorkspaceScreen({
    super.key,
    required this.courseId,
    this.initialLessonId,
    this.initialPositionSeconds,
  });

  final int courseId;
  final int? initialLessonId;
  final double? initialPositionSeconds;

  @override
  ConsumerState<LearningWorkspaceScreen> createState() =>
      _LearningWorkspaceScreenState();
}

class _LearningWorkspaceScreenState
    extends ConsumerState<LearningWorkspaceScreen> {
  LessonModel? _activeLesson;
  String? _activeVideoUrl;
  String? _activeTranscriptName;
  String? _activeCelebrity;
  String _transcriptText = '';
  List<TranscriptCue> _cues = const [];
  int _activeCueIndex = -1;

  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  int _playerEpoch = 0;
  String? _videoError;
  bool _isInitializingVideo = false;
  bool _isGeneratingAiVideo = false;
  String? _aiGenerationStatus;
  int _rateLimitSeconds = 0;

  Timer? _pollingTimer;
  Timer? _watchSyncTimer;
  Timer? _rateLimitTimer;

  @override
  void dispose() {
    _playerEpoch++;
    _pollingTimer?.cancel();
    _watchSyncTimer?.cancel();
    _rateLimitTimer?.cancel();
    _disposeVideoControllers();
    super.dispose();
  }

  void _disposeVideoControllers() {
    _videoController?.removeListener(_onVideoTick);
    _chewieController?.dispose();
    _videoController?.dispose();
    _chewieController = null;
    _videoController = null;
  }

  void _onVideoTick() {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) return;
    final currentSeconds = controller.value.position.inMilliseconds / 1000.0;
    if (_cues.isEmpty) return;

    final idx = _cues.indexWhere(
      (cue) =>
          currentSeconds >= cue.startSeconds && currentSeconds < cue.endSeconds,
    );
    if (idx != -1 && idx != _activeCueIndex && mounted) {
      setState(() => _activeCueIndex = idx);
    }
  }

  void _selectLesson(CourseLearningData data, LessonModel lesson) {
    final userCourse = _findPurchasedCourse();
    final savedData = userCourse?.progress.lessonData['${lesson.id}'];
    final aiUrl = savedData?.aiVideoUrl;
    final nextVideo = (aiUrl != null && aiUrl.isNotEmpty)
        ? aiUrl
        : (lesson.videoUrl ?? '');

    setState(() {
      _activeLesson = lesson;
      _activeCelebrity = savedData?.celebrity;
      _activeTranscriptName = savedData?.transcriptName;
      _transcriptText = savedData?.generatedTextContent ?? '';
      _cues = _transcriptText.isNotEmpty
          ? TranscriptCue.buildFromText(_transcriptText)
          : const [];
      _activeCueIndex = -1;
      _videoError = null;
    });

    if (_activeTranscriptName != null && _activeTranscriptName!.isNotEmpty) {
      _loadTranscript(_activeTranscriptName!, lessonId: lesson.id);
    }

    _initializePlayer(
      nextVideo,
      seekSeconds: widget.initialLessonId == lesson.id
          ? widget.initialPositionSeconds
          : savedData?.watchHistory?.currentTime,
    );

    unawaited(
      _safeSyncProgress(
        currentLesson: {
          'lessonId': lesson.id,
          if (lesson.moduleTitle != null) 'moduleTitle': lesson.moduleTitle,
        },
      ),
    );
  }

  Future<void> _safeSyncProgress({
    Map<String, dynamic>? currentLesson,
    Map<String, dynamic>? completedLesson,
    Map<String, dynamic>? lessonData,
  }) async {
    try {
      await ref
          .read(learningRepositoryProvider)
          .syncCourseProgress(
            courseId: widget.courseId,
            currentLesson: currentLesson,
            completedLesson: completedLesson,
            lessonData: lessonData,
          );
    } catch (_) {
      // Progress sync failures are non-fatal; keep learning flow uninterrupted.
    }
  }

  PurchasedCourse? _findPurchasedCourse() {
    final user = ref.read(authProvider).user;
    if (user == null) return null;
    for (final c in user.purchasedCourses) {
      if (c.courseId == widget.courseId) return c;
    }
    return null;
  }

  Future<void> _initializePlayer(String rawUrl, {double? seekSeconds}) async {
    final epoch = ++_playerEpoch;
    _watchSyncTimer?.cancel();
    _disposeVideoControllers();
    final resolved = EnvConfig.resolveMediaUrl(rawUrl);

    if (resolved == null || resolved.isEmpty) {
      if (mounted && epoch == _playerEpoch) {
        setState(() {
          _activeVideoUrl = null;
          _isInitializingVideo = false;
        });
      }
      return;
    }

    setState(() {
      _activeVideoUrl = resolved;
      _isInitializingVideo = true;
      _videoError = null;
    });

    VideoPlayerController? pendingVideoCtrl;
    ChewieController? pendingChewieCtrl;
    var videoInitialized = false;
    try {
      final token = await ref.read(tokenStorageProvider).readToken();
      if (!mounted || epoch != _playerEpoch) return;

      final headers = <String, String>{};
      if (resolved.contains('/api/ai/video/') &&
          token != null &&
          token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      final videoCtrl = VideoPlayerController.networkUrl(
        Uri.parse(resolved),
        httpHeaders: headers,
      );
      pendingVideoCtrl = videoCtrl;
      await videoCtrl.initialize();
      videoInitialized = true;
      if (!mounted || epoch != _playerEpoch) {
        pendingVideoCtrl = null;
        await videoCtrl.dispose();
        return;
      }

      if (seekSeconds != null && seekSeconds > 2) {
        final target = Duration(seconds: seekSeconds.round());
        if (target < videoCtrl.value.duration) {
          await videoCtrl.seekTo(target);
          if (!mounted || epoch != _playerEpoch) {
            pendingVideoCtrl = null;
            await videoCtrl.dispose();
            return;
          }
        }
      }

      final chewieCtrl = ChewieController(
        videoPlayerController: videoCtrl,
        autoPlay: false,
        looping: false,
        allowFullScreen: true,
        allowMuting: true,
      );
      pendingChewieCtrl = chewieCtrl;

      if (!mounted || epoch != _playerEpoch) {
        pendingChewieCtrl = null;
        pendingVideoCtrl = null;
        chewieCtrl.dispose();
        await videoCtrl.dispose();
        return;
      }

      videoCtrl.addListener(_onVideoTick);
      _watchSyncTimer?.cancel();
      _watchSyncTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _syncWatchHistory(),
      );

      pendingVideoCtrl = null;
      pendingChewieCtrl = null;

      setState(() {
        _videoController = videoCtrl;
        _chewieController = chewieCtrl;
        _isInitializingVideo = false;
        if (_transcriptText.isNotEmpty) {
          _cues = TranscriptCue.buildFromText(
            _transcriptText,
            totalDurationSeconds: videoCtrl.value.duration.inSeconds.toDouble(),
          );
        }
      });
    } catch (_) {
      pendingChewieCtrl?.dispose();
      final ctrlToDispose = pendingVideoCtrl;
      pendingVideoCtrl = null;
      if (ctrlToDispose != null) {
        if (videoInitialized) {
          await ctrlToDispose.dispose();
        } else {
          // If createWithOptions threw, video_player's _creatingCompleter
          // never completes and awaiting dispose() would hang indefinitely.
          unawaited(ctrlToDispose.dispose().catchError((_) {}));
        }
      }
      if (!mounted || epoch != _playerEpoch) return;
      setState(() {
        _isInitializingVideo = false;
        _videoError = 'Could not stream this video natively. Try generating an AI Mentor video lesson.';
      });
    }
  }

  Future<void> _loadTranscript(String filename, {required int lessonId}) async {
    try {
      final text = await ref
          .read(learningRepositoryProvider)
          .fetchTranscript(filename);
      if (!mounted || text.isEmpty) return;
      final durationSec =
          _videoController?.value.duration.inSeconds.toDouble() ?? 90.0;
      setState(() {
        _transcriptText = text;
        _cues = TranscriptCue.buildFromText(
          text,
          totalDurationSeconds: durationSec,
        );
      });
      await ref
          .read(learningRepositoryProvider)
          .syncCourseProgress(
            courseId: widget.courseId,
            lessonData: {
              'lessonId': lessonId,
              'data': {
                'transcriptName': filename,
                'generatedTextContent': text,
              },
            },
          );
    } catch (_) {}
  }

  Future<void> _syncWatchHistory() async {
    final ctrl = _videoController;
    final lesson = _activeLesson;
    if (ctrl == null || !ctrl.value.isInitialized || lesson == null) return;
    final pos = ctrl.value.position.inSeconds.toDouble();
    final dur = ctrl.value.duration.inSeconds.toDouble();
    if (dur <= 0 || pos <= 0) return;

    final pct = ((pos / dur) * 100).clamp(0.0, 100.0);
    final mins = (dur / 60).floor();
    final secs = (dur % 60).floor().toString().padLeft(2, '0');

    try {
      await ref
          .read(learningRepositoryProvider)
          .syncCourseProgress(
            courseId: widget.courseId,
            lessonData: {
              'lessonId': lesson.id,
              'data': {
                'watchHistory': {
                  'title': lesson.title,
                  'currentTime': pos,
                  'duration': dur,
                  'formattedDuration': '$mins:$secs',
                  'progressPercent': pct,
                  'lastWatched': DateTime.now().toUtc().toIso8601String(),
                  'status': pct >= 95 ? 'completed' : 'in-progress',
                },
              },
            },
          );
    } catch (_) {}
  }

  Future<void> _markCompleted() async {
    final lesson = _activeLesson;
    if (lesson == null) return;
    try {
      await ref
          .read(learningRepositoryProvider)
          .syncCourseProgress(
            courseId: widget.courseId,
            completedLesson: {
              'lessonId': lesson.id,
              'completedAt': DateTime.now().toUtc().toIso8601String(),
            },
          );
      await ref.read(authProvider.notifier).refreshProfile();
      ref.invalidate(courseLearningDataProvider(widget.courseId));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Completed "${lesson.title}"!')));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not mark lesson completed. Please try again.'),
        ),
      );
    }
  }

  Future<void> _openAiVoiceoverSheet() async {
    final lesson = _activeLesson;
    if (lesson == null) return;

    const celebrities = ['Modi ji', 'SRK', 'Salman Khan'];
    var selectedCelebrity = _activeCelebrity ?? celebrities.first;
    String? selectedVoiceId;

    await showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => Consumer(
        builder: (ctx, modalRef, _) {
          final voicesAsync = modalRef.watch(aiVoicesProvider);
          return StatefulBuilder(
            builder: (context, setSheetState) => Material3SheetScaffold(
              title: 'Generate AI Mentor Video',
              subtitle: 'Generate a narrated video explanation tailored to your learning preferences.',
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Mentor Persona',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: celebrities.map((celeb) {
                        return ChoiceChip(
                          label: Text(celeb),
                          selected: selectedCelebrity == celeb,
                          onSelected: (_) =>
                              setSheetState(() => selectedCelebrity = celeb),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Narration Voice',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    voicesAsync.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) =>
                          const Text('Default natural AI voice will be used.'),
                      data: (voices) {
                        selectedVoiceId ??= voices.isNotEmpty
                            ? voices.first.voiceId
                            : null;
                        if (selectedVoiceId == null) {
                          return const Text('Default AI voice will be used.');
                        }
                        return BottomSheetPickerField<String>(
                          label: 'Voice',
                          value: selectedVoiceId!,
                          options: voices
                              .map(
                                (v) => SheetPickerOption(
                                  value: v.voiceId,
                                  label: '${v.name} (${v.accent})',
                                  subtitle: '${v.gender} · ${v.description}',
                                ),
                              )
                              .toList(),
                          onChanged: (val) =>
                              setSheetState(() => selectedVoiceId = val),
                        );
                      },
                    ),
                  ],
                ),
              ),
              footer: Material3SheetFooter(
                cancelLabel: 'Cancel',
                onCancel: () => Navigator.pop(sheetCtx),
                confirmLabel: 'Generate AI Lesson',
                onConfirm: () {
                  Navigator.pop(sheetCtx);
                  _startAiVideoGeneration(
                    lesson: lesson,
                    celebrity: selectedCelebrity,
                    voiceId: selectedVoiceId,
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _startAiVideoGeneration({
    required LessonModel lesson,
    required String celebrity,
    String? voiceId,
  }) async {
    _pollingTimer?.cancel();
    setState(() {
      _isGeneratingAiVideo = true;
      _aiGenerationStatus = 'Starting AI video generation...';
      _videoError = null;
    });

    final repo = ref.read(learningRepositoryProvider);
    try {
      final initial = await repo.generateAiVideo(
        courseId: widget.courseId,
        lessonId: lesson.id,
        celebrity: celebrity,
        voiceId: voiceId,
      );

      if (initial.isReady && initial.videoUrl != null) {
        await _onAiVideoReady(initial, lesson: lesson, celebrity: celebrity);
        return;
      }

      final jobId = initial.jobId;
      if (jobId == null || jobId.isEmpty) {
        throw const ApiException(
          code: 'NO_JOB_ID',
          message: 'Video generation job ID was missing.',
        );
      }

      final startedAt = DateTime.now();
      _pollingTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (DateTime.now().difference(startedAt).inSeconds > 120) {
          timer.cancel();
          setState(() {
            _isGeneratingAiVideo = false;
            _aiGenerationStatus = 'Generation is taking longer than expected. Please check again shortly.';
          });
          return;
        }

        try {
          final status = await repo.pollJobStatus(jobId);
          if (!mounted) return;
          if (status.isReady && status.videoUrl != null) {
            timer.cancel();
            await _onAiVideoReady(status, lesson: lesson, celebrity: celebrity);
          } else if (status.isFailed) {
            timer.cancel();
            setState(() {
              _isGeneratingAiVideo = false;
              _aiGenerationStatus =
                  status.error ?? 'AI video generation failed.';
            });
          } else {
            setState(() {
              _aiGenerationStatus =
                  status.message ?? 'Rendering AI narration & slides...';
            });
          }
        } catch (_) {}
      });
    } on ApiException catch (e) {
      if (e.isRateLimited) {
        _startCooldown(e.retryAfterSeconds ?? 60);
      }
      if (!mounted) return;
      setState(() {
        _isGeneratingAiVideo = false;
        _aiGenerationStatus = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isGeneratingAiVideo = false;
        _aiGenerationStatus = 'Could not generate AI video. Please try again.';
      });
    }
  }

  Future<void> _onAiVideoReady(
    AiVideoJobResponse result, {
    required LessonModel lesson,
    required String celebrity,
  }) async {
    setState(() {
      _isGeneratingAiVideo = false;
      _aiGenerationStatus = null;
      _activeCelebrity = celebrity;
      _activeTranscriptName = result.transcriptName;
    });

    await _safeSyncProgress(
      lessonData: {
        'lessonId': lesson.id,
        'data': {
          'celebrity': celebrity,
          'aiVideoUrl': result.videoUrl,
          if (result.transcriptName != null)
            'transcriptName': result.transcriptName,
        },
      },
    );
    if (!mounted) return;

    if (result.transcriptName != null && result.transcriptName!.isNotEmpty) {
      await _loadTranscript(result.transcriptName!, lessonId: lesson.id);
    }
    await _initializePlayer(result.videoUrl!);
  }

  void _startCooldown(int seconds) {
    _rateLimitTimer?.cancel();
    setState(() => _rateLimitSeconds = seconds);
    _rateLimitTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_rateLimitSeconds <= 1) {
        timer.cancel();
        setState(() => _rateLimitSeconds = 0);
      } else {
        setState(() => _rateLimitSeconds--);
      }
    });
  }

  void _openLessonPicker(CourseLearningData data) {
    showAppBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => Material3SheetScaffold(
        title: 'Course Lessons',
        subtitle: 'Jump to any module or lesson in this course',
        maxHeightFactor: 0.85,
        body: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: data.modules.map((module) {
            return ExpansionTile(
              initiallyExpanded: true,
              title: Text(module.title),
              children: module.lessons.map((lesson) {
                final selected = _activeLesson?.id == lesson.id;
                final colors = sheetCtx.appColors;
                final colorScheme = Theme.of(sheetCtx).colorScheme;
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Material(
                    color: selected
                        ? colorScheme.primaryContainer
                        : colors.altSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      side: BorderSide(
                        color: selected ? colorScheme.primary : colors.border,
                        width: selected ? 1.5 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      selected: selected,
                      leading: Icon(
                        lesson.completed
                            ? LucideIcons.circleCheck
                            : LucideIcons.circlePlay,
                        size: 18,
                        color: lesson.completed
                            ? colors.success
                            : colorScheme.primary,
                      ),
                      title: Text(lesson.title),
                      subtitle: lesson.duration != null
                          ? Text(lesson.duration!)
                          : null,
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _selectLesson(data, lesson);
                      },
                    ),
                  ),
                );
              }).toList(),
            );
          }).toList(),
        ),
        footer: Material3SheetFooter(
          singleActionLabel: 'Close',
          onSingleAction: () => Navigator.pop(sheetCtx),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final learningAsync = ref.watch(
      courseLearningDataProvider(widget.courseId),
    );
    final colors = context.appColors;

    return Scaffold(
      appBar: AppBar(
        title: Text(_activeLesson?.title ?? context.l10n.learningWorkspace),
        actions: [
          IconButton(
            tooltip: 'Ask AI Mentor',
            onPressed: () => AiMentorBottomSheet.show(context),
            icon: const Icon(LucideIcons.sparkles, size: 20),
          ),
        ],
      ),
      body: SafeArea(
        child: learningAsync.when(
          loading: () => const SkeletonCardList(itemCount: 3, cardHeight: 140),
          error: (err, _) => ErrorRetryView(
            message: err.toString(),
            onRetry: () =>
                ref.invalidate(courseLearningDataProvider(widget.courseId)),
          ),
          data: (data) {
            if (_activeLesson == null && data.allLessons.isNotEmpty) {
              final targetId = widget.initialLessonId ?? data.currentLesson?.id;
              final initial = data.allLessons.firstWhere(
                (l) => l.id == targetId,
                orElse: () => data.allLessons.first,
              );
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _activeLesson == null) {
                  _selectLesson(data, initial);
                }
              });
            }

            final lesson = _activeLesson;
            final purchased = _findPurchasedCourse();
            final isLessonDone =
                lesson != null &&
                (lesson.completed ||
                    (purchased?.progress.completedLessons.any(
                          (c) => c.lessonId == lesson.id,
                        ) ??
                        false));

            return ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                _buildVideoSurface(context, lesson, colors),
                if (_rateLimitSeconds > 0 && _aiGenerationStatus != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  RateLimitBanner(
                    secondsRemaining: _rateLimitSeconds,
                    message: _aiGenerationStatus!,
                  ),
                ] else if (_aiGenerationStatus != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Row(
                        children: [
                          if (_isGeneratingAiVideo)
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.brandTeal,
                              ),
                            )
                          else
                            Icon(
                              LucideIcons.info,
                              size: 18,
                              color: colors.actionBlue,
                            ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(child: Text(_aiGenerationStatus!)),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _openLessonPicker(data),
                        icon: const Icon(LucideIcons.listVideo, size: 16),
                        label: const Text('All Lessons'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _isGeneratingAiVideo || _rateLimitSeconds > 0
                            ? null
                            : _openAiVoiceoverSheet,
                        icon: const Icon(LucideIcons.wandSparkles, size: 16),
                        label: const Text('AI Video'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (lesson != null) ...[
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      ActionChip(
                        avatar: const Icon(LucideIcons.layers, size: 16),
                        label: const Text('Flashcards'),
                        onPressed: () => context.push(
                          '/learning/${widget.courseId}/flashcards/${lesson.id}',
                          extra: _transcriptText,
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(LucideIcons.circleHelp, size: 16),
                        label: const Text('Lesson Quiz'),
                        onPressed: () => context.push(
                          '/learning/${widget.courseId}/quiz/${lesson.id}',
                          extra: _transcriptText.isNotEmpty
                              ? _transcriptText
                              : (lesson.content?.introduction ?? lesson.title),
                        ),
                      ),
                      ActionChip(
                        avatar: Icon(
                          isLessonDone
                              ? LucideIcons.circleCheck
                              : LucideIcons.check,
                          size: 16,
                          color: isLessonDone ? colors.success : null,
                        ),
                        label: Text(
                          isLessonDone ? 'Completed' : 'Mark Completed',
                        ),
                        onPressed: isLessonDone ? null : _markCompleted,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (_cues.isNotEmpty) ...[
                    Text(
                      'Synced AI Transcript (Tap to Seek)',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _cues.map((cue) {
                            final active = cue.index == _activeCueIndex;
                            return InkWell(
                              borderRadius: BorderRadius.circular(AppRadii.sm),
                              onTap: () {
                                _videoController?.seekTo(
                                  Duration(seconds: cue.startSeconds.round()),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.all(AppSpacing.sm),
                                margin: const EdgeInsets.only(bottom: 4),
                                decoration: BoxDecoration(
                                  color: active
                                      ? colors.transcriptHighlight
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    AppRadii.sm,
                                  ),
                                ),
                                child: Text(
                                  cue.text,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(
                                        fontWeight: active
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  if (lesson.content != null) ...[
                    Text(
                      'Lesson Notes',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (lesson.content!.introduction != null) ...[
                              Text(
                                lesson.content!.introduction!,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            if (lesson.content!.keyConcepts.isNotEmpty) ...[
                              Text(
                                'Key Concepts',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              ...lesson.content!.keyConcepts.map(
                                (concept) => Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        LucideIcons.check,
                                        size: 16,
                                        color: colors.brandTeal,
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(child: Text(concept)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildVideoSurface(
    BuildContext context,
    LessonModel? lesson,
    AppColors colors,
  ) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        child: Container(
          decoration: BoxDecoration(gradient: colors.heroGradient),
          child: _isInitializingVideo
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                )
              : (_chewieController != null
                    ? Chewie(controller: _chewieController!)
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.video,
                                size: 36,
                                color: colors.brandTeal,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                _videoError ?? 'Generate an AI Mentor video for this lesson or open the reference link.',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: Colors.white),
                              ),
                              if (lesson?.youtubeUrl != null &&
                                  lesson!.youtubeUrl!.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.md),
                                FilledButton.icon(
                                  onPressed: () => launchUrl(
                                    Uri.parse(lesson.youtubeUrl!),
                                    mode: LaunchMode.externalApplication,
                                  ),
                                  icon: const Icon(
                                    LucideIcons.externalLink,
                                    size: 16,
                                  ),
                                  label: const Text('Watch Reference Video'),
                                ),
                              ] else if (_activeVideoUrl != null) ...[
                                const SizedBox(height: AppSpacing.md),
                                FilledButton.icon(
                                  onPressed: () =>
                                      _initializePlayer(_activeVideoUrl!),
                                  icon: const Icon(
                                    LucideIcons.refreshCw,
                                    size: 16,
                                  ),
                                  label: const Text('Retry Stream'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )),
        ),
      ),
    );
  }
}
