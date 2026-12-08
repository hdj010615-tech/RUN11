import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/mypage_summary.dart';
import '../repositories/mypage_repository.dart';

const String kInitialStarterTier = 'BRONZE';

MyPageSummary createInitialMyPageSummary(String nickname) {
  return MyPageSummary(
    nickname: nickname,
    profileImageUrl: null,
    soloDistanceKm: 0.0,
    raidDistanceKm: 0.0,
    attendanceStreak: 0,
    isCheckedInToday: false,
    totalRaidCount: 0,
    tier: kInitialStarterTier,
    avgPace: "--'--\"",
    recentRuns: const <RunRecordItem>[],
  );
}

final mypageProvider =
    StateNotifierProvider<MyPageNotifier, AsyncValue<MyPageSummary>>((ref) {
  final nickname = ref.watch(authProvider).user?.nickname ?? '러너';
  return MyPageNotifier(ref.watch(mypageRepositoryProvider), nickname);
});

class MyPageNotifier extends StateNotifier<AsyncValue<MyPageSummary>> {
  final MyPageRepository _repo;
  final String _nickname;

  MyPageNotifier(this._repo, this._nickname)
      : super(AsyncValue.data(createInitialMyPageSummary(_nickname))) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final fetched = await _repo.fetchSummary(_nickname);
      state = AsyncValue.data(fetched);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// 초반 티어 및 모든 러닝/레이드/출석 기록을 0으로 초기화
  void resetToStarterState() {
    state = AsyncValue.data(createInitialMyPageSummary(_nickname));
  }

  Future<void> checkIn() async {
    final current = state.value;
    if (current == null || current.isCheckedInToday) return;

    await _repo.checkInAttendance();
    state = AsyncValue.data(
      current.copyWith(
        isCheckedInToday: true,
        attendanceStreak: current.attendanceStreak + 1,
      ),
    );
  }

  Future<void> updateProfileImage(String localPath) async {
    final current = state.value;
    if (current == null) return;

    final uploadedUrl = await _repo.uploadProfileImage(localPath);
    if (uploadedUrl != null) {
      state = AsyncValue.data(current.copyWith(profileImageUrl: uploadedUrl));
    }
  }
}