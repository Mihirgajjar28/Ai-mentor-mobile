import 'dart:async';

import 'package:ai_mentor/core/network/api_exception.dart';
import 'package:ai_mentor/core/providers/core_providers.dart';
import 'package:ai_mentor/core/storage/local_cache_service.dart';
import 'package:ai_mentor/core/storage/secure_storage_service.dart';
import 'package:ai_mentor/core/theme/app_theme.dart';
import 'package:ai_mentor/features/auth/models/user_model.dart';
import 'package:ai_mentor/features/auth/providers/auth_provider.dart';
import 'package:ai_mentor/features/courses/models/course_models.dart';
import 'package:ai_mentor/features/courses/providers/courses_provider.dart';
import 'package:ai_mentor/features/learning/models/learning_models.dart';
import 'package:ai_mentor/features/learning/presentation/learning_workspace_screen.dart';
import 'package:ai_mentor/features/learning/repositories/learning_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _SignedInAuthNotifier extends AuthNotifier {
  @override
  AuthState build() {
    return const AuthState(
      status: AuthStatus.authenticated,
      user: UserModel(
        id: 'user-1',
        firstName: 'Aarav',
        lastName: 'Sharma',
        name: 'Aarav Sharma',
        email: 'aarav@example.com',
        role: 'user',
        isProfileComplete: true,
      ),
    );
  }
}

class _FakeTokenStorage implements TokenStorage {
  @override
  Future<String?> readToken() async => 'fake-token';

  @override
  Future<void> writeToken(String token) async {}

  @override
  Future<String?> readAuthProvider() async => 'email';

  @override
  Future<void> writeAuthProvider(String provider) async {}

  @override
  Future<void> clearAll() async {}
}

class _FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  int _nextId = 1;
  final Map<int, String> createdUrls = {};
  final Map<int, StreamController<VideoEvent>> eventControllers = {};
  final Map<int, List<Completer<void>>> seekCompleters = {};
  final List<int> disposedIds = [];
  bool holdSeek = false;
  final Set<int> holdSeekForIds = {};

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = _nextId++;
    createdUrls[id] = options.dataSource.uri ?? '';
    eventControllers[id] = StreamController<VideoEvent>.broadcast();
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    return eventControllers[playerId]!.stream;
  }

  @override
  Future<void> dispose(int playerId) async {
    disposedIds.add(playerId);
    await eventControllers.remove(playerId)?.close();
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> seekTo(int playerId, Duration position) {
    if (holdSeek || holdSeekForIds.contains(playerId)) {
      final completer = Completer<void>();
      seekCompleters.putIfAbsent(playerId, () => []).add(completer);
      return completer.future;
    }
    return Future<void>.value();
  }

  @override
  Widget buildViewWithOptions(VideoViewOptions options) {
    return SizedBox(key: ValueKey('fake-video-${options.playerId}'));
  }

  void emitInitialized(
    int playerId, {
    Duration duration = const Duration(seconds: 120),
  }) {
    eventControllers[playerId]?.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: duration,
        size: const Size(1280, 720),
      ),
    );
  }

  void emitError(int playerId, String message) {
    eventControllers[playerId]?.addError(
      PlatformException(code: 'ERR', message: message),
    );
  }

  Future<void> disposeAll() async {
    for (final ctrl in eventControllers.values.toList()) {
      await ctrl.close();
    }
    eventControllers.clear();
  }
}

class _SignedInAuthNotifierWithProgress extends AuthNotifier {
  _SignedInAuthNotifierWithProgress(this._user);

  final UserModel _user;

  @override
  AuthState build() {
    return AuthState(status: AuthStatus.authenticated, user: _user);
  }
}

class _ControllableTokenStorage implements TokenStorage {
  final List<Completer<String?>> pendingReads = [];

  @override
  Future<String?> readToken() {
    final completer = Completer<String?>();
    pendingReads.add(completer);
    return completer.future;
  }

  @override
  Future<void> writeToken(String token) async {}

  @override
  Future<String?> readAuthProvider() async => 'email';

  @override
  Future<void> writeAuthProvider(String provider) async {}

  @override
  Future<void> clearAll() async {}
}

class _SyncCall {
  const _SyncCall({
    required this.courseId,
    this.currentLesson,
    this.completedLesson,
    this.lessonData,
  });

  final int courseId;
  final Map<String, dynamic>? currentLesson;
  final Map<String, dynamic>? completedLesson;
  final Map<String, dynamic>? lessonData;
}

class _StubLearningRepository extends LearningRepository {
  _StubLearningRepository(
    LocalCacheService cache, {
    required this.onSyncCourseProgress,
    this.aiVideoResponse,
    this.transcriptText = '',
  }) : super(Dio(), cache);

  final Future<void> Function(_SyncCall call) onSyncCourseProgress;
  final AiVideoJobResponse? aiVideoResponse;
  final String transcriptText;

  final List<_SyncCall> syncCalls = [];
  final List<String> fetchedTranscripts = [];

  @override
  Future<List<VoiceOption>> fetchVoices() async => const [
    VoiceOption(
      voiceId: 'en-US-GuyNeural',
      name: 'Guy',
      gender: 'Male',
      language: 'English',
      accent: 'US',
      description: 'Natural voice',
    ),
  ];

  @override
  Future<AiVideoJobResponse> generateAiVideo({
    required int courseId,
    required int lessonId,
    required String celebrity,
    String? voiceId,
    String? speechRate,
    String? speechPitch,
  }) async {
    return aiVideoResponse ??
        const AiVideoJobResponse(
          status: 'ready',
          videoUrl: 'https://example.com/ai-video.mp4',
          transcriptName: 'lesson-1.txt',
        );
  }

  @override
  Future<String> fetchTranscript(String filename) async {
    fetchedTranscripts.add(filename);
    return transcriptText;
  }

  @override
  Future<void> syncCourseProgress({
    required int courseId,
    Map<String, dynamic>? currentLesson,
    Map<String, dynamic>? completedLesson,
    Map<String, dynamic>? lessonData,
  }) async {
    final call = _SyncCall(
      courseId: courseId,
      currentLesson: currentLesson,
      completedLesson: completedLesson,
      lessonData: lessonData,
    );
    syncCalls.add(call);
    await onSyncCourseProgress(call);
  }
}

CourseLearningData _buildSampleCourse() {
  const lesson1 = LessonModel(
    id: 101,
    title: 'Intro to Neural Nets',
    duration: '10:00',
    moduleTitle: 'Foundations',
  );
  const lesson2 = LessonModel(
    id: 102,
    title: 'Backpropagation Basics',
    duration: '12:00',
    moduleTitle: 'Foundations',
  );
  return const CourseLearningData(
    courseId: 1,
    title: 'AI Engineering',
    modules: [
      ModuleModel(id: 1, title: 'Foundations', lessons: [lesson1, lesson2]),
    ],
    currentLesson: lesson1,
  );
}

Future<void> _pumpWorkspace(
  WidgetTester tester, {
  required SharedPreferences prefs,
  required _StubLearningRepository repo,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStorageProvider.overrideWithValue(_FakeTokenStorage()),
        authProvider.overrideWith(_SignedInAuthNotifier.new),
        learningRepositoryProvider.overrideWithValue(repo),
        courseLearningDataProvider(
          1,
        ).overrideWith((_) async => _buildSampleCourse()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const LearningWorkspaceScreen(courseId: 1),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'LearningWorkspaceScreen handles offline syncCourseProgress failures in _selectLesson without throwing',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _StubLearningRepository(
        LocalCacheService(prefs),
        onSyncCourseProgress: (_) async {
          throw const ApiException(
            code: 'NETWORK_ERROR',
            message: 'No internet connection',
          );
        },
      );

      await _pumpWorkspace(tester, prefs: prefs, repo: repo);

      expect(tester.takeException(), isNull);
      expect(find.text('Intro to Neural Nets'), findsOneWidget);
      expect(repo.syncCalls, hasLength(1));
      expect(repo.syncCalls.first.currentLesson?['lessonId'], 101);

      await tester.tap(find.text('All Lessons'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Backpropagation Basics'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Backpropagation Basics'), findsOneWidget);
      expect(repo.syncCalls, hasLength(2));
      expect(repo.syncCalls.last.currentLesson?['lessonId'], 102);
    },
  );

  testWidgets(
    'LearningWorkspaceScreen _onAiVideoReady loads transcript and initializes player when syncCourseProgress fails',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _StubLearningRepository(
        LocalCacheService(prefs),
        transcriptText: 'Hello learner. Welcome to neural networks.',
        aiVideoResponse: const AiVideoJobResponse(
          status: 'ready',
          videoUrl: 'https://example.com/ai-video.mp4',
          transcriptName: 'lesson-101.txt',
        ),
        onSyncCourseProgress: (_) async {
          throw const ApiException(
            code: 'SERVER_ERROR',
            message: 'Progress sync failed',
          );
        },
      );

      await _pumpWorkspace(tester, prefs: prefs, repo: repo);

      await tester.tap(find.text('AI Video'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate AI Lesson'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        repo.syncCalls.any(
          (call) =>
              call.lessonData?['data']?['aiVideoUrl'] ==
              'https://example.com/ai-video.mp4',
        ),
        isTrue,
      );
      expect(repo.fetchedTranscripts, contains('lesson-101.txt'));
      await tester.scrollUntilVisible(
        find.text('Synced AI Transcript (Tap to Seek)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('Synced AI Transcript (Tap to Seek)'),
        findsOneWidget,
      );
      expect(find.text('Progress sync failed'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Retry Stream'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Retry Stream'), findsOneWidget);
    },
  );

  testWidgets(
    'LearningWorkspaceScreen _markCompleted shows ApiException message on API error',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _StubLearningRepository(
        LocalCacheService(prefs),
        onSyncCourseProgress: (call) async {
          if (call.completedLesson != null) {
            throw const ApiException(
              code: 'OFFLINE',
              message: 'You are currently offline.',
            );
          }
        },
      );

      await _pumpWorkspace(tester, prefs: prefs, repo: repo);

      await tester.scrollUntilVisible(
        find.text('Mark Completed'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Mark Completed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Completed'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('You are currently offline.'), findsOneWidget);
    },
  );

  testWidgets(
    'LearningWorkspaceScreen _markCompleted catches non-ApiException errors and shows fallback SnackBar',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = _StubLearningRepository(
        LocalCacheService(prefs),
        onSyncCourseProgress: (call) async {
          if (call.completedLesson != null) {
            throw StateError('Unexpected failure');
          }
        },
      );

      await _pumpWorkspace(tester, prefs: prefs, repo: repo);

      await tester.scrollUntilVisible(
        find.text('Mark Completed'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Mark Completed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Completed'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text('Could not mark lesson completed. Please try again.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'LearningWorkspaceScreen ignores stale _initializePlayer result when switching lessons rapidly during readToken',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final tokenStorage = _ControllableTokenStorage();
      final repo = _StubLearningRepository(
        LocalCacheService(prefs),
        onSyncCourseProgress: (_) async {},
      );

      const lesson1 = LessonModel(
        id: 101,
        title: 'Intro to Neural Nets',
        duration: '10:00',
        moduleTitle: 'Foundations',
        videoUrl: 'https://example.com/lesson-1.mp4',
      );
      const lesson2 = LessonModel(
        id: 102,
        title: 'Backpropagation Basics',
        duration: '12:00',
        moduleTitle: 'Foundations',
      );
      const course = CourseLearningData(
        courseId: 1,
        title: 'AI Engineering',
        modules: [
          ModuleModel(id: 1, title: 'Foundations', lessons: [lesson1, lesson2]),
        ],
        currentLesson: lesson1,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            tokenStorageProvider.overrideWithValue(tokenStorage),
            authProvider.overrideWith(_SignedInAuthNotifier.new),
            learningRepositoryProvider.overrideWithValue(repo),
            courseLearningDataProvider(1).overrideWith((_) async => course),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const LearningWorkspaceScreen(courseId: 1),
          ),
        ),
      );

      // Wait for post-frame _selectLesson(lesson1) to start _initializePlayer.
      await tester.pump();
      await tester.pump();
      expect(tokenStorage.pendingReads, hasLength(1));

      // Switch to lesson2 (no video URL) before lesson1's readToken resolves.
      await tester.tap(find.text('All Lessons'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Backpropagation Basics'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Backpropagation Basics'), findsOneWidget);
      expect(
        find.text(
          'Generate an AI Mentor video for this lesson or open the reference link.',
        ),
        findsOneWidget,
      );

      // Now let lesson1's stale readToken resolve; it must not overwrite UI state.
      tokenStorage.pendingReads.first.complete('stale-token');
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Backpropagation Basics'), findsOneWidget);
      expect(
        find.text(
          'Generate an AI Mentor video for this lesson or open the reference link.',
        ),
        findsOneWidget,
      );
      expect(find.text('Retry Stream'), findsNothing);
    },
  );

  group('LearningWorkspaceScreen video controller race conditions', () {
    late VideoPlayerPlatform originalPlatform;
    late _FakeVideoPlayerPlatform fakePlatform;

    setUp(() {
      originalPlatform = VideoPlayerPlatform.instance;
      fakePlatform = _FakeVideoPlayerPlatform();
      VideoPlayerPlatform.instance = fakePlatform;
    });

    tearDown(() async {
      VideoPlayerPlatform.instance = originalPlatform;
      await fakePlatform.disposeAll();
    });

    testWidgets(
      'disposes stale controller when Lesson A finishes initialize() after Lesson B',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = _StubLearningRepository(
          LocalCacheService(prefs),
          onSyncCourseProgress: (_) async {},
        );

        const lessonA = LessonModel(
          id: 101,
          title: 'Lesson A',
          duration: '10:00',
          moduleTitle: 'Foundations',
          videoUrl: 'https://example.com/lesson-a.mp4',
        );
        const lessonB = LessonModel(
          id: 102,
          title: 'Lesson B',
          duration: '12:00',
          moduleTitle: 'Foundations',
          videoUrl: 'https://example.com/lesson-b.mp4',
        );
        const course = CourseLearningData(
          courseId: 1,
          title: 'AI Engineering',
          modules: [
            ModuleModel(id: 1, title: 'Foundations', lessons: [lessonA, lessonB]),
          ],
          currentLesson: lessonA,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              tokenStorageProvider.overrideWithValue(_FakeTokenStorage()),
              authProvider.overrideWith(_SignedInAuthNotifier.new),
              learningRepositoryProvider.overrideWithValue(repo),
              courseLearningDataProvider(1).overrideWith((_) async => course),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const LearningWorkspaceScreen(courseId: 1),
            ),
          ),
        );

        await tester.pump();
        await tester.pump();
        expect(fakePlatform.createdUrls[1], 'https://example.com/lesson-a.mp4');

        // Switch rapidly to Lesson B while Lesson A is still initializing.
        await tester.tap(find.text('All Lessons'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Lesson B'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(fakePlatform.createdUrls[2], 'https://example.com/lesson-b.mp4');

        // Lesson B finishes initializing first.
        fakePlatform.emitInitialized(2);
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('fake-video-2')), findsOneWidget);
        expect(fakePlatform.disposedIds, isEmpty);

        // Lesson A finishes initializing late -> must be disposed without overwriting Lesson B.
        fakePlatform.emitInitialized(1);
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(fakePlatform.disposedIds, equals([1]));
        expect(find.byKey(const ValueKey('fake-video-2')), findsOneWidget);
        expect(find.byKey(const ValueKey('fake-video-1')), findsNothing);
        expect(find.text('Lesson B'), findsOneWidget);

        // Unmount screen -> active Lesson B controller must also be disposed.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        expect(fakePlatform.disposedIds, equals([1, 2]));
      },
    );

    testWidgets(
      'disposes stale controller when Lesson A finishes seekTo() after Lesson B',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = _StubLearningRepository(
          LocalCacheService(prefs),
          onSyncCourseProgress: (_) async {},
        );

        const lessonA = LessonModel(
          id: 101,
          title: 'Lesson A',
          duration: '10:00',
          moduleTitle: 'Foundations',
          videoUrl: 'https://example.com/lesson-a.mp4',
        );
        const lessonB = LessonModel(
          id: 102,
          title: 'Lesson B',
          duration: '12:00',
          moduleTitle: 'Foundations',
          videoUrl: 'https://example.com/lesson-b.mp4',
        );
        const course = CourseLearningData(
          courseId: 1,
          title: 'AI Engineering',
          modules: [
            ModuleModel(id: 1, title: 'Foundations', lessons: [lessonA, lessonB]),
          ],
          currentLesson: lessonA,
        );
        final user = const UserModel(
          id: 'user-1',
          firstName: 'Aarav',
          lastName: 'Sharma',
          name: 'Aarav Sharma',
          email: 'aarav@example.com',
          role: 'user',
          isProfileComplete: true,
          purchasedCourses: [
            PurchasedCourse(
              courseId: 1,
              courseTitle: 'AI Engineering',
              progress: CourseProgress(
                lessonData: {
                  '101': LessonDataEntry(
                    watchHistory: WatchHistoryEntry(
                      title: 'Lesson A',
                      currentTime: 30,
                      duration: 120,
                      formattedDuration: '2:00',
                      progressPercent: 25,
                      status: 'in-progress',
                    ),
                  ),
                },
              ),
            ),
          ],
        );

        fakePlatform.holdSeekForIds.add(1);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              tokenStorageProvider.overrideWithValue(_FakeTokenStorage()),
              authProvider.overrideWith(
                () => _SignedInAuthNotifierWithProgress(user),
              ),
              learningRepositoryProvider.overrideWithValue(repo),
              courseLearningDataProvider(1).overrideWith((_) async => course),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const LearningWorkspaceScreen(courseId: 1),
            ),
          ),
        );

        await tester.pump();
        await tester.pump();
        expect(fakePlatform.createdUrls[1], 'https://example.com/lesson-a.mp4');

        // Lesson A initializes and stalls inside seekTo(30s).
        fakePlatform.emitInitialized(1);
        await tester.pump();
        await tester.pump();
        expect(fakePlatform.seekCompleters[1], hasLength(1));

        // Switch to Lesson B while Lesson A is awaiting seekTo().
        await tester.tap(find.text('All Lessons'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Lesson B'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        fakePlatform.emitInitialized(2);
        await tester.pump();
        await tester.pump();

        expect(find.byKey(const ValueKey('fake-video-2')), findsOneWidget);
        expect(fakePlatform.disposedIds, isEmpty);

        // Lesson A's seekTo finishes late -> must dispose Lesson A without touching Lesson B.
        fakePlatform.seekCompleters[1]!.first.complete();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(fakePlatform.disposedIds, equals([1]));
        expect(find.byKey(const ValueKey('fake-video-2')), findsOneWidget);
        expect(find.byKey(const ValueKey('fake-video-1')), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        expect(fakePlatform.disposedIds, equals([1, 2]));
      },
    );

    testWidgets(
      'ignores stale initialize() error after Lesson B succeeded',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = _StubLearningRepository(
          LocalCacheService(prefs),
          onSyncCourseProgress: (_) async {},
        );

        const lessonA = LessonModel(
          id: 101,
          title: 'Lesson A',
          duration: '10:00',
          moduleTitle: 'Foundations',
          videoUrl: 'https://example.com/lesson-a.mp4',
        );
        const lessonB = LessonModel(
          id: 102,
          title: 'Lesson B',
          duration: '12:00',
          moduleTitle: 'Foundations',
          videoUrl: 'https://example.com/lesson-b.mp4',
        );
        const course = CourseLearningData(
          courseId: 1,
          title: 'AI Engineering',
          modules: [
            ModuleModel(id: 1, title: 'Foundations', lessons: [lessonA, lessonB]),
          ],
          currentLesson: lessonA,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              tokenStorageProvider.overrideWithValue(_FakeTokenStorage()),
              authProvider.overrideWith(_SignedInAuthNotifier.new),
              learningRepositoryProvider.overrideWithValue(repo),
              courseLearningDataProvider(1).overrideWith((_) async => course),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const LearningWorkspaceScreen(courseId: 1),
            ),
          ),
        );

        await tester.pump();
        await tester.pump();

        // Switch to Lesson B and finish initializing it.
        await tester.tap(find.text('All Lessons'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Lesson B'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        fakePlatform.emitInitialized(2);
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('fake-video-2')), findsOneWidget);

        // Lesson A fails late -> must not replace Lesson B or show an error.
        fakePlatform.emitError(1, 'Network timeout');
        await tester.pump();
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('fake-video-2')), findsOneWidget);
        expect(
          find.text(
            'Could not stream this video natively. Try generating an AI Mentor video lesson.',
          ),
          findsNothing,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets(
      'disposes controller cleanly if screen unmounts during initialize()',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final repo = _StubLearningRepository(
          LocalCacheService(prefs),
          onSyncCourseProgress: (_) async {},
        );

        const lessonA = LessonModel(
          id: 101,
          title: 'Lesson A',
          duration: '10:00',
          moduleTitle: 'Foundations',
          videoUrl: 'https://example.com/lesson-a.mp4',
        );
        const course = CourseLearningData(
          courseId: 1,
          title: 'AI Engineering',
          modules: [
            ModuleModel(id: 1, title: 'Foundations', lessons: [lessonA]),
          ],
          currentLesson: lessonA,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              tokenStorageProvider.overrideWithValue(_FakeTokenStorage()),
              authProvider.overrideWith(_SignedInAuthNotifier.new),
              learningRepositoryProvider.overrideWithValue(repo),
              courseLearningDataProvider(1).overrideWith((_) async => course),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const LearningWorkspaceScreen(courseId: 1),
            ),
          ),
        );

        await tester.pump();
        await tester.pump();
        expect(fakePlatform.createdUrls[1], 'https://example.com/lesson-a.mp4');

        // Unmount before Lesson A finishes initializing.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(fakePlatform.disposedIds, isEmpty);

        // Lesson A finishes initializing after unmount -> must dispose without throwing.
        fakePlatform.emitInitialized(1);
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(fakePlatform.disposedIds, equals([1]));
      },
    );
  });
}
