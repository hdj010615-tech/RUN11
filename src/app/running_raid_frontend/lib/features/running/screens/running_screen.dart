import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

enum _RunPhase {
  idle,     // 0. 시작 전 지도 화면
  running,  // 1. 러닝 진행 중 (주황 화면)
  paused,   // 2. 일시정지 (상단 지도 + 중단 수치 + 종료/재개 버튼)
  finished, // 3. 러닝 종료 결과 요약 화면
}

class RunningScreen extends ConsumerStatefulWidget {
  const RunningScreen({super.key});

  @override
  ConsumerState<RunningScreen> createState() => _RunningScreenState();
}

class _RunningScreenState extends ConsumerState<RunningScreen> {
  // =========================================================================
  // [TEMP_TEST_START] 배포 시 false로 바꾸거나 아래 임시 테스트 블록을 삭제하세요.
  // =========================================================================
  static const bool _enableTestSimControls = true;
  bool _isAutoSimulating = false;
  int _simRouteIndex = 0;

  static const List<LatLng> _simTrackPoints = [
    LatLng(35.1578, 129.0591),
    LatLng(35.1589, 129.0601),
    LatLng(35.1602, 129.0612),
    LatLng(35.1616, 129.0604),
    LatLng(35.1625, 129.0588),
    LatLng(35.1620, 129.0570),
    LatLng(35.1608, 129.0558),
    LatLng(35.1593, 129.0555),
    LatLng(35.1581, 129.0569),
    LatLng(35.1578, 129.0591),
  ];
  // =========================================================================
  // [TEMP_TEST_END]
  // =========================================================================

  final Completer<GoogleMapController> _idleMapController = Completer();

  _RunPhase _phase = _RunPhase.idle;
  Timer? _clockTimer;
  StreamSubscription<Position>? _positionSub;

  // 실제 GPS 측정 데이터
  int _elapsedSeconds = 0;
  double _distanceMeters = 0.0;
  double _elevationGainMeters = 0.0;
  double? _lastAltitude;
  LatLng? _lastPosition;

  int _bpm = 0;
  int _cadence = 0;
  String _runTitle = '수요일 오후 러닝';
  DateTime _startedAt = DateTime.now();

  // 실제 이동한 GPS 경로 좌표
  final List<LatLng> _recordedRoute = [];

  static const LatLng _initialCenter = LatLng(35.1578, 129.0591);

  @override
  void dispose() {
    _clockTimer?.cancel();
    _positionSub?.cancel();
    super.dispose();
  }

  /// 위치 권한 확인 및 요청
  Future<bool> _ensureLocationPermission() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return false;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  /// 실제 GPS 위치 스트림 구독 시작
  Future<void> _startGpsTracking() async {
    await _positionSub?.cancel();
    final hasPermission = await _ensureLocationPermission();
    if (!hasPermission) return;

    // 시작 직후 현재 위치 1회 확보
    try {
      final initialPos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
        ),
      );
      if (mounted && _phase == _RunPhase.running) {
        final startLatLng = LatLng(initialPos.latitude, initialPos.longitude);
        setState(() {
          _lastPosition = startLatLng;
          _lastAltitude = initialPos.altitude;
          if (_recordedRoute.isEmpty) {
            _recordedRoute.add(startLatLng);
          }
        });
      }
    } catch (_) {}

    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 3, // 3미터 이상 실제 이동 시마다 갱신
    );

    _positionSub =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
      (Position pos) {
        if (!mounted || _phase != _RunPhase.running) return;

        final newPoint = LatLng(pos.latitude, pos.longitude);
        setState(() {
          if (_lastPosition != null) {
            final deltaMeters = Geolocator.distanceBetween(
              _lastPosition!.latitude,
              _lastPosition!.longitude,
              newPoint.latitude,
              newPoint.longitude,
            );
            // GPS 튐(100m 이상 순간이동) 필터링 후 실제 거리 누적
            if (deltaMeters > 0.5 && deltaMeters < 100.0) {
              _distanceMeters += deltaMeters;
              _recordedRoute.add(newPoint);
              _updateLiveBiometrics(pos.speed);
            }
          } else {
            _recordedRoute.add(newPoint);
          }

          if (_lastAltitude != null && pos.altitude > _lastAltitude!) {
            final altDiff = pos.altitude - _lastAltitude!;
            if (altDiff < 20.0) {
              _elevationGainMeters += altDiff;
            }
          }

          _lastPosition = newPoint;
          _lastAltitude = pos.altitude;
        });
      },
      onError: (_) {},
    );
  }

  void _updateLiveBiometrics(double speedMps) {
    // 실제 이동 속도(m/s)에 비례해 추정 심박수 및 케이던스 반영
    if (speedMps > 0.5) {
      _bpm = (132 + (speedMps * 8)).clamp(120, 188).round();
      _cadence = (156 + (speedMps * 5)).clamp(150, 192).round();
    }
  }

  void _startNewRun() {
    _clockTimer?.cancel();
    _positionSub?.cancel();

    setState(() {
      _phase = _RunPhase.running;
      _elapsedSeconds = 0;
      _distanceMeters = 0.0;
      _elevationGainMeters = 0.0;
      _lastAltitude = null;
      _lastPosition = null;
      _bpm = 0;
      _cadence = 0;
      _isAutoSimulating = false;
      _simRouteIndex = 0;
      _startedAt = DateTime.now();
      _runTitle = _defaultSessionTitle(_startedAt);
      _recordedRoute.clear();
    });

    _resumeTimersAndTracking();
  }

  void _resumeTimersAndTracking() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _phase != _RunPhase.running) return;
      setState(() {
        _elapsedSeconds += 1;

        // [TEMP_TEST_START] 자동 시뮬레이션 스위치가 켜져 있을 때만 가상 이동
        if (_enableTestSimControls && _isAutoSimulating) {
          _simulateRunStep(metersToAdd: 3.3, secondsToAdd: 0);
        }
        // [TEMP_TEST_END]
      });
    });

    _startGpsTracking();
  }

  void _pauseRun() {
    _clockTimer?.cancel();
    _positionSub?.cancel();
    setState(() => _phase = _RunPhase.paused);
  }

  void _resumeRun() {
    setState(() => _phase = _RunPhase.running);
    _resumeTimersAndTracking();
  }

  void _finishRun() {
    _clockTimer?.cancel();
    _positionSub?.cancel();
    setState(() {
      _isAutoSimulating = false;
      _phase = _RunPhase.finished;
    });
  }

  void _resetToIdleMap() {
    _clockTimer?.cancel();
    _positionSub?.cancel();
    setState(() {
      _phase = _RunPhase.idle;
      _elapsedSeconds = 0;
      _distanceMeters = 0.0;
      _elevationGainMeters = 0.0;
      _isAutoSimulating = false;
      _recordedRoute.clear();
    });
  }

  // =========================================================================
  // [TEMP_TEST_START] 임시 주행 시뮬레이션 헬퍼 (나중에 이 메서드만 삭제하면 됨)
  // =========================================================================
  void _simulateRunStep({required double metersToAdd, int secondsToAdd = 0}) {
    setState(() {
      _distanceMeters += metersToAdd;
      _elapsedSeconds += secondsToAdd;
      _elevationGainMeters += metersToAdd * 0.004;
      _bpm = 152 + (_elapsedSeconds % 8);
      _cadence = 172 + (_elapsedSeconds % 4);

      if (_recordedRoute.isEmpty) {
        _recordedRoute.add(_simTrackPoints.first);
      }
      final targetPointsCount =
          ((_distanceMeters / 120).floor() + 2).clamp(2, 60);
      while (_recordedRoute.length < targetPointsCount) {
        _simRouteIndex = (_simRouteIndex + 1) % _simTrackPoints.length;
        _recordedRoute.add(_simTrackPoints[_simRouteIndex]);
      }
    });
  }

  Widget _buildTempTestOverlay() {
    if (!_enableTestSimControls) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '[임시 테스트] 자동 주행',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF2B190A),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                height: 24,
                child: Switch.adaptive(
                  value: _isAutoSimulating,
                  activeTrackColor: const Color(0xFF111111),
                  onChanged: (v) => setState(() => _isAutoSimulating = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TempSimChip(
                label: '+0.25km 뜀',
                onTap: () =>
                    _simulateRunStep(metersToAdd: 250, secondsToAdd: 80),
              ),
              const SizedBox(width: 8),
              _TempSimChip(
                label: '+1.00km 뜀',
                onTap: () =>
                    _simulateRunStep(metersToAdd: 1000, secondsToAdd: 315),
              ),
            ],
          ),
        ],
      ),
    );
  }
  // =========================================================================
  // [TEMP_TEST_END]
  // =========================================================================

  double get _distanceKm => _distanceMeters / 1000.0;

  String _defaultSessionTitle(DateTime dt) {
    const weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];
    final dayName = weekdays[dt.weekday - 1];
    final period = dt.hour < 12
        ? '오전'
        : dt.hour < 18
            ? '오후'
            : '야간';
    return '$dayName $period 러닝';
  }

  String get _formattedDuration {
    final hours = _elapsedSeconds ~/ 3600;
    final mins = (_elapsedSeconds % 3600) ~/ 60;
    final secs = _elapsedSeconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String get _formattedPace {
    if (_distanceKm < 0.01 || _elapsedSeconds < 2) return '-\'--\'\'';
    final secPerKm = (_elapsedSeconds / _distanceKm).round();
    final min = secPerKm ~/ 60;
    final sec = secPerKm % 60;
    return '$min\'${sec.toString().padLeft(2, '0')}\'\'';
  }

  int get _calories => (_distanceKm * 65).round();

  String get _formattedDateHeader {
    final y = _startedAt.year;
    final m = _startedAt.month;
    final d = _startedAt.day;
    final ampm = _startedAt.hour < 12 ? '오전' : '오후';
    final h = _startedAt.hour % 12 == 0 ? 12 : _startedAt.hour % 12;
    final min = _startedAt.minute.toString().padLeft(2, '0');
    return '$y. $m. $d. - $ampm $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _RunPhase.idle:
        return _buildIdleMapView(context);
      case _RunPhase.running:
        return _buildRunningOrangeView(context);
      case _RunPhase.paused:
        return _buildPausedView(context);
      case _RunPhase.finished:
        return _buildFinishedSummaryView(context);
    }
  }

  /// 0. 시작 전 지도 화면 (구글 지도 + 좌측 상단 뒤로가기 + 하단 시작 버튼)
  Widget _buildIdleMapView(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFFF2F1EC),
      body: SizedBox(
        width: screenSize.width,
        height: screenSize.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GoogleMap(
              initialCameraPosition: const CameraPosition(
                target: _initialCenter,
                zoom: 15.2,
              ),
              myLocationEnabled: true,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              compassEnabled: false,
              mapToolbarEnabled: false,
              onMapCreated: (controller) {
                if (!_idleMapController.isCompleted) {
                  _idleMapController.complete(controller);
                }
              },
            ),
            Positioned(
              top: 0,
              left: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.only(left: 16, top: 14),
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.94),
                    shape: const CircleBorder(),
                    elevation: 3,
                    shadowColor: Colors.black26,
                    child: InkWell(
                      onTap: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/home');
                        }
                      },
                      customBorder: const CircleBorder(),
                      child: const SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(
                          Icons.arrow_back_rounded,
                          size: 22,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 36),
                  child: Center(
                    child: GestureDetector(
                      onTap: _startNewRun,
                      child: Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE85D2A),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFE85D2A)
                                  .withValues(alpha: 0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Padding(
                            padding: EdgeInsets.only(left: 5),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 46,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 1. 개인러닝 시작 후 1번째 UI (주황 배경 + 실시간 거리·페이스 + 퍼즈 버튼)
  Widget _buildRunningOrangeView(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE69143),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            children: [
              // 상단 3열 메트릭: 페이스 / BPM / 시간
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _TopStatColumn(
                    value: _formattedPace,
                    label: '페이스',
                  ),
                  _TopStatColumn(
                    value: _bpm > 0 ? '$_bpm' : '--',
                    label: 'BPM',
                  ),
                  _TopStatColumn(
                    value: _formattedDuration,
                    label: '시간',
                  ),
                ],
              ),

              const Spacer(flex: 2),

              // 중앙 대형 기울임꼴 평균 페이스
              Text(
                _formattedPace,
                style: const TextStyle(
                  fontSize: 64,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFF111111),
                  letterSpacing: -1.5,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '평균 페이스',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF5A3718),
                ),
              ),
              const SizedBox(height: 12),

              // 현재 실제 누적 거리 표시
              Text(
                '${_distanceKm.toStringAsFixed(2)} km',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF111111),
                ),
              ),

              const SizedBox(height: 16),

              // [TEMP_TEST_START] 나중에 한 번에 지울 수 있는 임시 테스트 버튼 영역
              _buildTempTestOverlay(),
              // [TEMP_TEST_END]

              const Spacer(flex: 2),

              // 하단 중앙 검정 원형 퍼즈(일시정지) 버튼
              GestureDetector(
                onTap: _pauseRun,
                child: Container(
                  width: 82,
                  height: 82,
                  decoration: const BoxDecoration(
                    color: Color(0xFF111111),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.pause_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _PageDot(active: false),
                  const SizedBox(width: 8),
                  const _PageDot(active: true),
                  const SizedBox(width: 8),
                  const _PageDot(active: false),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  /// 2. 일시정지 2번째 UI (상단 지도 + 6개 스탯 + 검정 종료 버튼 & 주황 재개 버튼)
  Widget _buildPausedView(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final currentPos =
        _recordedRoute.isNotEmpty ? _recordedRoute.last : _initialCenter;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          // 상단 구글 지도 (실제 이동한 GPS 경로 표시)
          SizedBox(
            height: screenHeight * 0.34,
            width: double.infinity,
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: currentPos,
                zoom: 15.6,
              ),
              myLocationEnabled: true,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              compassEnabled: false,
              mapToolbarEnabled: false,
              polylines: {
                if (_recordedRoute.length >= 2)
                  Polyline(
                    polylineId: const PolylineId('paused_route'),
                    points: _recordedRoute,
                    color: const Color(0xFFE69143),
                    width: 5,
                  ),
              },
            ),
          ),

          Expanded(
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _GridMetricItem(
                            value: _distanceKm.toStringAsFixed(2),
                            label: '킬로미터',
                          ),
                        ),
                        Expanded(
                          child: _GridMetricItem(
                            value: _formattedPace,
                            label: '평균 페이스',
                          ),
                        ),
                        Expanded(
                          child: _GridMetricItem(
                            value: _formattedDuration,
                            label: '시간',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: _GridMetricItem(
                            value: '$_calories',
                            label: '칼로리',
                          ),
                        ),
                        Expanded(
                          child: _GridMetricItem(
                            value: '${_elevationGainMeters.round()}m',
                            label: '고도',
                          ),
                        ),
                        Expanded(
                          child: _GridMetricItem(
                            value: _bpm > 0 ? '$_bpm' : '--',
                            label: 'BPM',
                          ),
                        ),
                      ],
                    ),

                    const Spacer(),

                    // 하단 나란한 2개 원형 버튼: 검정 종료(■) / 주황 재개(▶)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GestureDetector(
                          onTap: _finishRun,
                          child: Container(
                            width: 82,
                            height: 82,
                            decoration: const BoxDecoration(
                              color: Color(0xFF111111),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.stop_rounded,
                                color: Colors.white,
                                size: 34,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 44),
                        GestureDetector(
                          onTap: _resumeRun,
                          child: Container(
                            width: 82,
                            height: 82,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE69143),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Padding(
                                padding: EdgeInsets.only(left: 4),
                                child: Icon(
                                  Icons.play_arrow_rounded,
                                  color: Color(0xFF111111),
                                  size: 42,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const _PageDot(active: false),
                        const SizedBox(width: 8),
                        const _PageDot(active: true),
                        const SizedBox(width: 8),
                        const _PageDot(active: false),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 3. 러닝 종료 3번째 UI (기록 상세 리포트 + 달린 킬로미터 + 하단 경로 지도)
  Widget _buildFinishedSummaryView(BuildContext context) {
    final hasRoute = _recordedRoute.length >= 2;
    final routePoints = hasRoute
        ? _recordedRoute
        : [_lastPosition ?? _initialCenter, _lastPosition ?? _initialCenter];

    final kmMilestoneCount = _distanceKm.floor();
    final Set<Marker> kmMarkers = {};

    if (hasRoute) {
      for (int i = 1; i <= kmMilestoneCount; i++) {
        final ratio = (i / _distanceKm).clamp(0.0, 1.0);
        final idx = (ratio * (routePoints.length - 1)).round();
        kmMarkers.add(
          Marker(
            markerId: MarkerId('km_$i'),
            position: routePoints[idx],
            icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueGreen),
            infoWindow: InfoWindow(title: '$i km'),
          ),
        );
      }
      kmMarkers.add(
        Marker(
          markerId: const MarkerId('finish_point'),
          position: routePoints.last,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: InfoWindow(
            title: '완주 지점',
            snippet: '${_distanceKm.toStringAsFixed(2)} km',
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: _resetToIdleMap,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                      color: Colors.black87,
                    ),
                  ),
                  TextButton(
                    onPressed: _resetToIdleMap,
                    child: const Text(
                      '완료',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFE85D2A),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Text(
                _formattedDateHeader,
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.black54,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      _runTitle,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _showEditTitleDialog(context),
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 20,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ),
              const Divider(height: 20, color: Color(0xFFEEEEEE)),

              // 실제 달린 킬로미터 대형 표시
              Text(
                _distanceKm.toStringAsFixed(2),
                style: const TextStyle(
                  fontSize: 64,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: Color(0xFF111111),
                  height: 1.05,
                  letterSpacing: -1.5,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '킬로미터',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.black54,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 24),

              Row(
                children: [
                  Expanded(
                    child: _SummaryStatBlock(
                      value: _formattedPace,
                      label: '평균 페이스',
                    ),
                  ),
                  Expanded(
                    child: _SummaryStatBlock(
                      value: _formattedDuration,
                      label: '시간',
                    ),
                  ),
                  Expanded(
                    child: _SummaryStatBlock(
                      value: '$_calories',
                      label: '칼로리',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: _SummaryStatBlock(
                      value: '${_elevationGainMeters.round()} m',
                      label: '고도 상승',
                    ),
                  ),
                  Expanded(
                    child: _SummaryStatBlock(
                      value: _bpm > 0 ? '$_bpm' : '--',
                      label: '평균 심박수',
                      trailingIcon: Icons.favorite_border_rounded,
                    ),
                  ),
                  Expanded(
                    child: _SummaryStatBlock(
                      value: _cadence > 0 ? '$_cadence' : '--',
                      label: '케이던스',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // 하단 러닝 경로 지도 (실제 달린 경로 초록색 Polyline + 1km 단위 마커)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 230,
                  width: double.infinity,
                  child: GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: routePoints[routePoints.length ~/ 2],
                      zoom: 14.8,
                    ),
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false,
                    compassEnabled: false,
                    mapToolbarEnabled: false,
                    markers: kmMarkers,
                    polylines: {
                      if (hasRoute)
                        Polyline(
                          polylineId: const PolylineId('finished_route'),
                          points: routePoints,
                          color: const Color(0xFF7CB342),
                          width: 6,
                        ),
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditTitleDialog(BuildContext context) {
    final controller = TextEditingController(text: _runTitle);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('러닝 제목 수정',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '예: 일요일 야간 러닝'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () {
              final next = controller.text.trim();
              if (next.isNotEmpty) {
                setState(() => _runTitle = next);
              }
              Navigator.pop(ctx);
            },
            child: const Text('저장'),
          ),
        ],
      ),
    );
  }
}

class _TempSimChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _TempSimChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _TopStatColumn extends StatelessWidget {
  final String value;
  final String label;

  const _TopStatColumn({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: Color(0xFF111111),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF5A3718),
          ),
        ),
      ],
    );
  }
}

class _GridMetricItem extends StatelessWidget {
  final String value;
  final String label;

  const _GridMetricItem({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w900,
            color: Color(0xFF111111),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.black54,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SummaryStatBlock extends StatelessWidget {
  final String value;
  final String label;
  final IconData? trailingIcon;

  const _SummaryStatBlock({
    required this.value,
    required this.label,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: Color(0xFF111111),
              ),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 4),
              Icon(trailingIcon, size: 15, color: Colors.black45),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.black54,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PageDot extends StatelessWidget {
  final bool active;

  const _PageDot({required this.active});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? const Color(0xFF111111) : Colors.black26,
      ),
    );
  }
}