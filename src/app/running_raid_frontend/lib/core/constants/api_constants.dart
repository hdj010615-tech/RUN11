class ApiConstants {
  // Android 에뮬레이터는 10.0.2.2, 실기기는 PC의 로컬 IP로 변경하세요.
  static const String baseUrl = 'http://10.0.2.2:3000/api';

  // Auth
  static const String checkEmail = '/auth/check-email';
  static const String signup = '/auth/signup';
  static const String login = '/auth/login';

  // MyPage
  static const String mypageSummary = '/mypage/summary';
  static const String attendance = '/mypage/attendance';
  static const String profileImage = '/mypage/profile-image';
  static const String recentRuns = '/runs/recent';
}