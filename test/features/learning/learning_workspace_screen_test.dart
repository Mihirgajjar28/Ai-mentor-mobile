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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}
