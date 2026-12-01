import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '../auth/providers/auth_provider.dart';
import '../mypage/providers/mypage_provider.dart';

final hasShownInitialAttendanceProvider = StateProvider<bool>((ref) => false);

class HomeWelcomeScreen extends ConsumerStatefulWidget {
  const HomeWelcomeScreen({super.key});

  @override
  ConsumerState<HomeWelcomeScreen> createState() => _HomeWelcomeScreenState();
}

class _HomeWelcomeScreenState extends ConsumerState<HomeWelcomeScreen> {
  bool _autoCheckedDone = false;
  late bool _showCalendarOverlay;
  bool _isMenuOpen = false;

  late DateTime _now;
  Timer? _clockTimer;

  GoogleMapController? _mapController;
  double _currentBearing = 25.0;

  // 기본 중심 좌표 (동서대학교 캠퍼스 필드)
  static const LatLng _runnerPosition = LatLng(35.1456, 129.0072);
  // 인근 보스 레이드 타워 좌표
  static const LatLng _raidSpot = LatLng(35.1463, 129.0086);

  static const CameraPosition _initialCamera = CameraPosition(
    target: _runnerPosition,
    zoom: 18.0,
    tilt: 60.0, // 포켓몬 GO 특유의 비스듬한 3D 필드 각도
    bearing: 25.0,
  );

  // 포켓몬 GO 필드 스타일 JSON (웹 호환을 위해 weight 값을 정수로 설정)
  static const String _pokemonGoStyle = '''
  [
    {"elementType": "labels", "stylers": [{"visibility": "off"}]},
    {"featureType": "landscape", "elementType": "geometry.fill", "stylers": [{"color": "#95e88d"}]},
    {"featureType": "landscape.man_made", "elementType": "geometry.fill", "stylers": [{"color": "#82db7b"}]},
    {"featureType": "landscape.man_made", "elementType": "geometry.stroke", "stylers": [{"color": "#6bc464"}, {"weight": 2}]},
    {"featureType": "poi.park", "elementType": "geometry.fill", "stylers": [{"color": "#74d66d"}]},
    {"featureType": "poi.school", "elementType": "geometry.fill", "stylers": [{"color": "#8de386"}]},
    {"featureType": "road", "elementType": "geometry.fill", "stylers": [{"color": "#e3f6ff"}]},
    {"featureType": "road", "elementType": "geometry.stroke", "stylers": [{"color": "#5bc0eb"}, {"weight": 3}]},
    {"featureType": "road.arterial", "elementType": "geometry.fill", "stylers": [{"color": "#ffffff"}]},
    {"featureType": "road.arterial", "elementType": "geometry.stroke", "stylers": [{"color": "#3da9fc"}, {"weight": 3}]},
    {"featureType": "water", "elementType": "geometry.fill", "stylers": [{"color": "#4ea8de"}]}
  ]
  ''';

  // 내 러너 탐색 반경 + 보스 레이드 존 원형 오버레이
  final Set<Circle> _circles = {
    // 내 위치 바깥쪽 연한 탐색 레이더 링
    Circle(
      circleId: const CircleId('runner_radar_outer'),
      center: _runnerPosition,
      radius: 48,
      fillColor: const Color(0xFF4FC3F7).withValues(alpha: 0.18),
      strokeColor: const Color(0xFF29B6F6).withValues(alpha: 0.7),
      strokeWidth: 2,
    ),
    // 내 위치 안쪽 발밑 링
    Circle(
      circleId: const CircleId('runner_radar_inner'),
      center: _runnerPosition,
      radius: 16,
      fillColor: const Color(0xFF00E5FF).withValues(alpha: 0.35),
      strokeColor: Colors.white,
      strokeWidth: 2,
    ),
    // 보스 레이드 체육관(스팟) 구역
    Circle(
      circleId: const CircleId('raid_boss_zone'),
      center: _raidSpot,
      radius: 42,
      fillColor: const Color(0xFFFF5252).withValues(alpha: 0.28),
      strokeColor: const Color(0xFFFF1744),
      strokeWidth: 2,
    ),
  };

  // 러너 마커 & 보스 레이드 마커
  final Set<Marker> _markers = {
    Marker(
      markerId: const MarkerId('my_runner_marker'),
      position: _runnerPosition,
      infoWindow: const InfoWindow(
        title: '🏃 내 위치 (탐색 중)',
        snippet: '주변 보스 레이드 구역까지 140m',
      ),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
    ),
    Marker(
      markerId: const MarkerId('raid_boss_tower'),
      position: _raidSpot,
      infoWindow: const InfoWindow(
        title: '🔥 보스 레이드 출현!',
        snippet: '탭하여 협동 러닝 레이드 입장',
      ),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
    ),
  };

  // 탐색 경로 가이드 라인
  final Set<Polyline> _polylines = {
    const Polyline(
      polylineId: PolylineId('quest_route'),
      color: Color(0xFFFFEA00),
      width: 6,
      points: [
        _runnerPosition,
        LatLng(35.1459, 129.0079),
        _raidSpot,
      ],
    ),
  };

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();

    final alreadyShown = ref.read(hasShownInitialAttendanceProvider);
    _showCalendarOverlay = !alreadyShown;

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!alreadyShown) {
        ref.read(hasShownInitialAttendanceProvider.notifier).state = true;
      }
      _runAutoCheckIn();
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _runAutoCheckIn() async {
    if (_autoCheckedDone) return;
    final summary = ref.read(mypageProvider).value;
    if (summary != null && !summary.isCheckedInToday) {
      _autoCheckedDone = true;
      await ref.read(mypageProvider.notifier).checkIn();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('오늘의 자동 출석이 완료되었습니다!'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _navigateTo(String route) {
    setState(() {
      _isMenuOpen = false;
      _showCalendarOverlay = false;
    });
    context.go(route);
  }

  // 나침반 클릭 시 3D 카메라를 45도씩 회전시키며 내 위치 중심으로 정렬
  void _rotateFieldCamera() {
    setState(() {
      _currentBearing = (_currentBearing + 45.0) % 360.0;
    });
    _mapController?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: _runnerPosition,
          zoom: 18.0,
          tilt: 60.0,
          bearing: _currentBearing,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncSummary = ref.watch(mypageProvider);
    final authUser = ref.watch(authProvider).user;

    asyncSummary.whenData((data) {
      if (!data.isCheckedInToday && !_autoCheckedDone) {
        Future.microtask(_runAutoCheckIn);
      }
    });

    final summary = asyncSummary.value;
    final tier = summary?.tier ?? 'SILVER II';
    final streak = summary?.attendanceStreak ?? 1;

    final dateText = DateFormat('yyyy/MM/dd').format(_now);
    final timeText = DateFormat('HH:mm:ss').format(_now);

    return Scaffold(
      body: Stack(
        children: [
          // [배경 레이어 0] 포켓몬 GO 스타일 3D 필드 지도
          Positioned.fill(
            child: GoogleMap(
              initialCameraPosition: _initialCamera,
              style: _pokemonGoStyle,
              circles: _circles,
              markers: _markers,
              polylines: _polylines,
              myLocationEnabled: false,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              compassEnabled: false,
              mapToolbarEnabled: false,
              onMapCreated: (controller) {
                _mapController = controller;
              },
            ),
          ),

          // 포켓몬 GO 상단 하늘 지평선 그라데이션 연출 (터치 통과)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 150,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF9BE7FF).withValues(alpha: 0.72),
                      const Color(0xFFD4F6FF).withValues(alpha: 0.25),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 메뉴 오픈 시 반투명 라임 오버레이
          if (_isMenuOpen)
            Positioned.fill(
              child: PointerInterceptor(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _isMenuOpen = false),
                  child: Container(
                    color: const Color(0xFFF6FCEB).withValues(alpha: 0.78),
                  ),
                ),
              ),
            ),

          // [UI 레이어 1] 상단 위젯들 & 하단 메뉴 버튼들
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      PointerInterceptor(
                        child: _FloatingBadgeBox(
                          child: Text(
                            dateText,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                      ),
                      PointerInterceptor(
                        child: _FloatingBadgeBox(
                          child: Text(
                            timeText,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.black87,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // 체크인 달력 버튼
                      PointerInterceptor(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() {
                              _isMenuOpen = false;
                              _showCalendarOverlay = true;
                            });
                          },
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFF81D4FA), width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.calendar_month, size: 22, color: Color(0xFF2E7D32)),
                                const SizedBox(height: 2),
                                Text(
                                  '$streak일',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 개인 러닝 티어 표시
                      if (!_isMenuOpen)
                        PointerInterceptor(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _navigateTo('/mypage'),
                            child: Container(
                              width: 118,
                              height: 118,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.96),
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFF66BB6A), width: 2.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.14),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.shield, size: 28, color: Color(0xFF2E7D32)),
                                  const SizedBox(height: 4),
                                  Text(
                                    tier,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  Text(
                                    authUser?.nickname ?? '러너',
                                    style: const TextStyle(fontSize: 10, color: Colors.black54),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(width: 118, height: 118),

                      // 현재 날씨 창 + 나침반 버튼
                      Column(
                        children: [
                          if (!_isMenuOpen)
                            PointerInterceptor(
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.95),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFF81D4FA), width: 1.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.12),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.wb_sunny_rounded, size: 20, color: Colors.orange),
                                    SizedBox(height: 2),
                                    Text(
                                      '14°C',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            const SizedBox(width: 56, height: 56),
                          const SizedBox(height: 10),

                          // 나침반 버튼: 누를 때마다 3D 필드를 45도씩 회전
                          PointerInterceptor(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _rotateFieldCamera,
                              child: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.96),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: const Color(0xFF81D4FA), width: 1.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.14),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Transform.rotate(
                                  angle: -_currentBearing * 3.14159 / 180,
                                  child: const Icon(
                                    Icons.explore,
                                    size: 22,
                                    color: Color(0xFFE53935),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                  const Spacer(),

                  // 하단 중앙: 노란 메인 버튼 + 방사형 3개 버튼
                  SizedBox(
                    width: 250,
                    height: 195,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        if (_isMenuOpen) ...[
                          Positioned(
                            bottom: 124,
                            child: PointerInterceptor(
                              child: _CircleMenuAction(
                                size: 54,
                                color: const Color(0xFFF27D7D),
                                icon: Icons.local_fire_department,
                                label: '레이드',
                                onTap: () => _navigateTo('/raid'),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 16,
                            bottom: 58,
                            child: PointerInterceptor(
                              child: _CircleMenuAction(
                                size: 54,
                                color: const Color(0xFFB5F2C8),
                                icon: Icons.person,
                                label: 'MY',
                                onTap: () => _navigateTo('/mypage'),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 16,
                            bottom: 58,
                            child: PointerInterceptor(
                              child: _CircleMenuAction(
                                size: 54,
                                color: const Color(0xFF64F5E8),
                                icon: Icons.directions_run,
                                label: '러닝',
                                onTap: () => _navigateTo('/running'),
                              ),
                            ),
                          ),
                        ],

                        PointerInterceptor(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              setState(() {
                                _isMenuOpen = !_isMenuOpen;
                              });
                            },
                            child: Container(
                              width: 100,
                              height: 100,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE6EE9C),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Icon(
                                _isMenuOpen ? Icons.close : Icons.menu,
                                size: 36,
                                color: const Color(0xFF333333),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),

          // [오버레이 레이어 2] 자동출석 달력
          if (_showCalendarOverlay)
            Positioned.fill(
              child: PointerInterceptor(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.25),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: SafeArea(
                    child: Column(
                      children: [
                        const Spacer(flex: 1),
                        SizedBox(
                          height: 360,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                margin: const EdgeInsets.only(top: 14, right: 14),
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDDF5B8),
                                  borderRadius: BorderRadius.circular(18),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.14),
                                      blurRadius: 14,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${_now.year}년 ${_now.month}월 출석부',
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFF2D4214),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF4A6B22),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            '연속 $streak일째',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    Expanded(
                                      child: _MiniAttendanceCalendar(
                                        today: _now.day,
                                        streak: streak,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      '${authUser?.nickname ?? '러너'}님, 오늘 자동 출석이 완료되었습니다!',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF3E5C1B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              Positioned(
                                right: 0,
                                top: 0,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    setState(() => _showCalendarOverlay = false);
                                  },
                                  child: Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF7CE8A6),
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.15),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(Icons.close, size: 20, color: Colors.black87),
                                  ),
                                ),
                              ),

                              Positioned(
                                right: 18,
                                top: 50,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _navigateTo('/running'),
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFC5D1B0),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white, width: 1.5),
                                    ),
                                    child: const Icon(
                                      Icons.explore,
                                      size: 20,
                                      color: Color(0xFF2D4214),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(flex: 2),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() {
                              _showCalendarOverlay = false;
                              _isMenuOpen = true;
                            });
                          },
                          child: Container(
                            width: 90,
                            height: 90,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE6EE9C),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.menu, size: 32, color: Color(0xFF333333)),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FloatingBadgeBox extends StatelessWidget {
  final Widget child;
  const _FloatingBadgeBox({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF81D4FA), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _CircleMenuAction extends StatelessWidget {
  final double size;
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _CircleMenuAction({
    required this.size,
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: Colors.black87),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniAttendanceCalendar extends StatelessWidget {
  final int today;
  final int streak;

  const _MiniAttendanceCalendar({
    required this.today,
    required this.streak,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final daysInMonth = DateUtils.getDaysInMonth(now.year, now.month);
    final startStreakDay = (today - streak + 1).clamp(1, today);

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: daysInMonth,
      itemBuilder: (context, index) {
        final day = index + 1;
        final isChecked = day >= startStreakDay && day <= today;
        final isToday = day == today;

        return Container(
          decoration: BoxDecoration(
            color: isChecked ? const Color(0xFF4A6B22) : Colors.white.withValues(alpha: 0.65),
            shape: BoxShape.circle,
            border: isToday ? Border.all(color: Colors.deepOrange, width: 2) : null,
          ),
          child: Center(
            child: Text(
              '$day',
              style: TextStyle(
                fontSize: 11,
                fontWeight: isChecked ? FontWeight.bold : FontWeight.normal,
                color: isChecked ? Colors.white : Colors.black87,
              ),
            ),
          ),
        );
      },
    );
  }
}