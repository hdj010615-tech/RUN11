import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/network/dio_client.dart';
import '../models/mypage_summary.dart';

final mypageRepositoryProvider = Provider<MyPageRepository>((ref) {
  return MyPageRepository(ref.watch(dioProvider));
});

class MyPageRepository {
  final Dio _dio;
  MyPageRepository(this._dio);

  Future<MyPageSummary> fetchSummary(String fallbackNickname) async {
    try {
      final res = await _dio.get(ApiConstants.mypageSummary);
      return MyPageSummary.fromJson(res.data as Map<String, dynamic>);
    } on DioException {
      // 초기/오프라인 상태: 초반 티어 및 기록 0으로 반환
      await Future.delayed(const Duration(milliseconds: 200));
      return MyPageSummary(
        nickname: fallbackNickname,
        soloDistanceKm: 0.0,
        raidDistanceKm: 0.0,
        attendanceStreak: 0,
        isCheckedInToday: false,
        totalRaidCount: 0,
        tier: 'BRONZE',
        avgPace: "--'--\"",
        recentRuns: const <RunRecordItem>[],
      );
    }
  }

  Future<void> checkInAttendance() async {
    try {
      await _dio.post(ApiConstants.attendance);
    } on DioException {
      await Future.delayed(const Duration(milliseconds: 200));
    }
  }

  Future<String?> uploadProfileImage(String filePath) async {
    try {
      final formData = FormData.fromMap({
        'image': await MultipartFile.fromFile(filePath),
      });
      final res = await _dio.post(ApiConstants.profileImage, data: formData);
      return res.data['profileImageUrl'] as String?;
    } on DioException {
      return filePath;
    }
  }
}