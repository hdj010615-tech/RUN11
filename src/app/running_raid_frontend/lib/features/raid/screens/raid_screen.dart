import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/providers/auth_provider.dart';
import '../providers/raid_provider.dart';
import '../services/raid_socket_service.dart';

class RaidScreen extends ConsumerWidget {
  const RaidScreen({super.key});

  /// 관리자(ADMIN) 전용 레이드 개설 다이얼로그 -> POST /api/admin/raids
  void _showCreateRaidDialog(BuildContext context, WidgetRef ref) {
    final bossNameController = TextEditingController(text: '심연의 카이저');
    final durationController = TextEditingController(text: '45');
    final targetHpController = TextEditingController(text: '15.0');
    int startAfterMinutes = 15;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      Icon(Icons.shield_rounded, color: Colors.deepOrange),
                      SizedBox(width: 8),
                      Text(
                        'ADMIN · 신규 보스 레이드 개설',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: bossNameController,
                    decoration: InputDecoration(
                      labelText: '보스 이름',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: durationController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: '진행 시간 (분)',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: targetHpController,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: '목표 거리 / 보스 HP (km)',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: startAfterMinutes,
                    decoration: InputDecoration(
                      labelText: '레이드 시작 시간 설정',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('즉시 시작 (테스트용)')),
                      DropdownMenuItem(value: 15, child: Text('15분 후 시작 (30분 전 대기실)')),
                      DropdownMenuItem(value: 30, child: Text('30분 후 시작 (정규 대기실)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => startAfterMinutes = v);
                    },
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: () async {
                      final bossName = bossNameController.text.trim().isEmpty
                          ? '신규 레이드 보스'
                          : bossNameController.text.trim();
                      final duration =
                          int.tryParse(durationController.text.trim()) ?? 45;
                      final targetHp =
                          double.tryParse(targetHpController.text.trim()) ?? 15.0;

                      await ref.read(raidProvider.notifier).createAdminRaid(
                            bossName: bossName,
                            startTime:
                                DateTime.now().add(Duration(minutes: startAfterMinutes)),
                            durationMinutes: duration,
                            targetHpKm: targetHp,
                          );

                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      '레이드 개설 및 대기실 오픈',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// 대기실 참여자 프로필 조회 및 실시간 채팅 바텀시트
  void _showLobbyChatAndParticipantsSheet(BuildContext context, WidgetRef ref) {
    final chatController = TextEditingController();
    final authUser = ref.read(authProvider).user;
    final myUserId = authUser?.id ?? 'user_local';
    final myNickname = authUser?.nickname ?? '러너';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final state = sheetRef.watch(raidProvider);

            return SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.78,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  14,
                  18,
                  MediaQuery.of(ctx).viewInsets.bottom + 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '대기실 참여자 프로필 & 실시간 채팅',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 68,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: state.lobbyParticipants.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final p = state.lobbyParticipants[idx];
                          return GestureDetector(
                            onTap: () => _showParticipantProfileDialog(ctx, p),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3F6EE),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFC5D8B0)),
                              ),
                              child: Row(
                                children: [
                                  const CircleAvatar(
                                    radius: 18,
                                    backgroundColor: Color(0xFF4A6B22),
                                    child: Icon(Icons.person,
                                        size: 18, color: Colors.white),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.nickname,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        '${p.tier} · 프로필 보기 >',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const Divider(height: 20),
                    Expanded(
                      child: ListView.builder(
                        itemCount: state.chatMessages.length,
                        itemBuilder: (_, idx) {
                          final msg = state.chatMessages[idx];
                          if (msg.isSystem) {
                            return Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                msg.text,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          }

                          final isMe = msg.senderId == myUserId;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Column(
                              crossAxisAlignment: isMe
                                  ? CrossAxisAlignment.end
                                  : CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${msg.nickname} (${msg.tier})',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black54,
                                      ),
                                    ),
                                    if (!isMe) ...[
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: () => _showReportDialog(
                                            ctx, sheetRef, msg),
                                        child: const Text(
                                          '[신고/퇴장]',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.redAccent,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isMe
                                        ? const Color(0xFFE3F5B5)
                                        : const Color(0xFFEEEEEE),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    msg.text,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: chatController,
                            decoration: InputDecoration(
                              hintText: '파티원에게 메시지 보내기 (비속어 자동 차단)',
                              hintStyle: const TextStyle(fontSize: 12),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: () {
                            final blockReason = sheetRef
                                .read(raidProvider.notifier)
                                .sendLobbyChat(
                                  userId: myUserId,
                                  nickname: myNickname,
                                  rawText: chatController.text,
                                );

                            if (blockReason != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(blockReason),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                            } else {
                              chatController.clear();
                            }
                          },
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFF4A6B22),
                          ),
                          icon: const Icon(Icons.send_rounded, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showParticipantProfileDialog(
      BuildContext context, RaidLobbyParticipant p) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const CircleAvatar(
              backgroundColor: Color(0xFF4A6B22),
              child: Icon(Icons.directions_run, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.nickname,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w900)),
                Text(p.tier,
                    style: const TextStyle(
                        fontSize: 12,
                        color: Colors.deepOrange,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('• 총 누적 주행 거리: ${p.totalDistanceKm.toStringAsFixed(1)} km'),
            const SizedBox(height: 6),
            Text('• 보스 레이드 토벌 성공: ${p.raidClearCount}회'),
            const SizedBox(height: 6),
            Text('• 착용 러닝화: ${p.mainShoe}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
  }

  void _showReportDialog(
      BuildContext context, WidgetRef ref, RaidChatMessageEvent msg) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('채팅 신고 및 퇴장 처리',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        content: Text(
            '[${msg.nickname}] 님의 메시지("${msg.text}")를 비매너/비속어 사유로 신고하고 대기실에서 퇴장시킬까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () {
              ref.read(raidProvider.notifier).reportAndKickParticipant(
                    targetMessage: msg,
                    reason: '비속어 및 비매너 채팅 신고',
                  );
              Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('신고 및 퇴장'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final raidState = ref.watch(raidProvider);
    final authUser = ref.watch(authProvider).user;
    final isAdmin = authUser?.isAdmin == true;

    ref.listen<String?>(
      raidProvider.select((s) => s.cheatWarningMessage),
      (prev, next) {
        if (next != null && next != prev) {
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Row(
                children: [
                  Icon(Icons.gpp_bad_rounded, color: Colors.red, size: 26),
                  SizedBox(width: 8),
                  Text('부정 주행 경고', style: TextStyle(fontWeight: FontWeight.w900)),
                ],
              ),
              content: Text(next, style: const TextStyle(height: 1.4)),
              actions: [
                FilledButton(
                  onPressed: () {
                    ref.read(raidProvider.notifier).dismissCheatWarning();
                    Navigator.pop(ctx);
                  },
                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                  child: const Text('확인 (공격 무효화)'),
                ),
              ],
            ),
          );
        }
      },
    );

    ref.listen<String?>(
      raidProvider.select((s) => s.kickedReasonMessage),
      (prev, next) {
        if (next != null && next != prev) {
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: const Text('대기실 강제 퇴장 안내',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              content: Text(next),
              actions: [
                FilledButton(
                  onPressed: () {
                    ref.read(raidProvider.notifier).dismissKickedReason();
                    ref.read(raidProvider.notifier).exitRaidBattle();
                    Navigator.pop(ctx);
                  },
                  child: const Text('확인'),
                ),
              ],
            ),
          );
        }
      },
    );

    ref.listen<String?>(
      raidProvider.select((s) => s.toastNoticeMessage),
      (prev, next) {
        if (next != null && next != prev) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(next),
              duration: const Duration(seconds: 4),
              behavior: SnackBarBehavior.floating,
            ),
          );
          ref.read(raidProvider.notifier).clearToastNotice();
        }
      },
    );

    if (raidState.isInBattle && raidState.activeRoom != null) {
      return const _RaidBattleScreen();
    }

    return Scaffold(
      backgroundColor: Colors.white,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            heroTag: 'lobby_chat_btn',
            onPressed: () => _showLobbyChatAndParticipantsSheet(context, ref),
            backgroundColor: const Color(0xFF4A6B22),
            foregroundColor: Colors.white,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            label: Text(
              '채팅 · 파티원 (${raidState.lobbyParticipants.length})',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(height: 10),
            FloatingActionButton.extended(
              heroTag: 'admin_create_raid_btn',
              onPressed: () => _showCreateRaidDialog(context, ref),
              backgroundColor: Colors.deepOrange,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                '레이드 개설',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => context.go('/home'),
                    child: Container(
                      width: 56,
                      height: 34,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD9D9D9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        size: 18,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  const Text(
                    '보스 레이드 대기실',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(width: 56),
                ],
              ),
              const SizedBox(height: 18),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.only(bottom: 110),
                  itemCount: raidState.rooms.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 18),
                  itemBuilder: (context, index) {
                    final room = raidState.rooms[index];
                    return GestureDetector(
                      onTap: () {
                        ref.read(raidProvider.notifier).enterRaidBattle(
                              room: room,
                              userId: authUser?.id ?? 'user_local',
                              nickname: authUser?.nickname ?? '러너',
                            );
                      },
                      child: SizedBox(
                        height: 152,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: double.infinity,
                              height: 140,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD9D9D9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '레이드 ${index + 1} · ${room.bossName}',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.black87,
                                        ),
                                      ),
                                      Text(
                                        'HP ${room.targetHpKm.toStringAsFixed(1)}km',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFD32F2F),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '난이도: ${room.calculatedDifficulty}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '참여 티어: ${room.participantTiers.join(', ')} (${room.durationMinutes}분 제한)',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned(
                              right: -4,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF8CC8F5),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  '${room.remainingTimeBadgeText} · 입장 >',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.black87,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RaidBattleScreen extends ConsumerWidget {
  const _RaidBattleScreen();

  void _confirmAbandonPenalty(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.deepOrange, size: 26),
            SizedBox(width: 8),
            Text('레이드 무단 이탈 경고', style: TextStyle(fontWeight: FontWeight.w900)),
          ],
        ),
        content: const Text(
          '보스 토벌이 완료되기 전에 중도 이탈하면:\n\n'
          '• 티어 포인트(-15 RP) 차감 및 30분 매칭 제한 패널티가 부과됩니다.\n'
          '• 남은 파티원들의 목표 거리가 자동 재보정됩니다.\n\n'
          '정말 이탈하시겠습니까?',
          style: TextStyle(fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('계속 달리기'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(raidProvider.notifier).abandonRaidWithPenalty();
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('패널티 감수 및 이탈'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(raidProvider);
    final room = state.activeRoom!;
    final hpRatio =
        state.bossMaxHp > 0 ? (state.bossRemainingHp / state.bossMaxHp) : 0.0;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => _confirmAbandonPenalty(context, ref),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD9D9D9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.exit_to_app_rounded, size: 15),
                          SizedBox(width: 4),
                          Text(
                            '중도 이탈',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'GPS 보정 · 재연결 보호 ON',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF2E6B27),
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: () {
                      ref.read(raidProvider.notifier).finishRaidAndShowResult();
                      _showRaidResultSheet(context, ref);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black87,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 32),
                    ),
                    child: const Text(
                      '정산 종료',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F6EE),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFC5D8B0)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '🛠️ 레이드 & 필드 검증 [테스트 모드]',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                        Switch.adaptive(
                          value: state.isMockMode,
                          onChanged: (v) =>
                              ref.read(raidProvider.notifier).toggleMockMode(v),
                        ),
                      ],
                    ),
                    if (state.isMockMode) ...[
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => ref
                                  .read(raidProvider.notifier)
                                  .triggerMockNormalRun(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF4A6B22),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                textStyle: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                              child: const Text('정상 (+0.15km / 160 SPM)'),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => ref
                                  .read(raidProvider.notifier)
                                  .triggerMockVehicleCheat(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.redAccent,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                textStyle: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                              child: const Text('치팅 (+0.50km / 0 SPM)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => ref
                              .read(raidProvider.notifier)
                              .simulatePartyMemberAbandon(),
                          icon: const Icon(Icons.person_off_outlined, size: 15),
                          label: const Text(
                            '파티원 1명 중도 이탈 시뮬레이션 (목표 HP 보정 테스트)',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 240,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD9D9D9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '내 기록: ${state.myDistanceKm.toStringAsFixed(2)}km · 페이스 ${state.myPaceFormatted}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 195,
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD9D9D9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '목표 ${state.bossMaxHp.toStringAsFixed(1)}km / 남은 ${state.bossRemainingHp.toStringAsFixed(2)}km',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: Container(
                  width: 165,
                  height: 185,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF4D4D),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.red.withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        room.bossName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const Icon(
                        Icons.whatshot_rounded,
                        size: 76,
                        color: Colors.white,
                      ),
                      Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: hpRatio,
                              minHeight: 10,
                              backgroundColor: Colors.black38,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Color(0xFFFFEB3B),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'HP ${(hpRatio * 100).toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFD9D9D9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '실시간 레이드 참여자 순위 (${state.rankings.length}명)',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 8),
                    ...List.generate(state.rankings.length, (idx) {
                      final r = state.rankings[idx];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${idx + 1}위  ${r.nickname}${r.isMe ? " (나)" : ""}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight:
                                    r.isMe ? FontWeight.w900 : FontWeight.w600,
                                color: r.isMe
                                    ? const Color(0xFF2E6B27)
                                    : Colors.black87,
                              ),
                            ),
                            Text(
                              '${r.distanceKm.toStringAsFixed(2)} km · ${r.pace}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFD9D9D9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: state.combatLogs
                      .map(
                        (log) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            log,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRaidResultSheet(BuildContext context, WidgetRef ref) {
    final state = ref.read(raidProvider);
    final totalPartyKm = state.rankings.fold<double>(
      0.0,
      (sum, item) => sum + item.distanceKm,
    );
    final myRankIndex = state.rankings.indexWhere((r) => r.isMe);
    final myRank = myRankIndex >= 0 ? myRankIndex + 1 : 1;

    showModalBottomSheet(
      context: context,
      isDismissible: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '🏆 보스 레이드 결과 정산',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              Text(
                '내 최종 순위: 전체 ${state.rankings.length}명 중 $myRank위 · 총 ${state.myDistanceKm.toStringAsFixed(2)}km (페이스 ${state.myPaceFormatted})',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4A6B22),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                '파티원별 데미지 기여도 차트',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              ...state.rankings.map((r) {
                final ratio =
                    totalPartyKm > 0 ? (r.distanceKm / totalPartyKm) : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${r.nickname}${r.isMe ? " (나)" : ""}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${r.distanceKm.toStringAsFixed(2)}km (${(ratio * 100).toStringAsFixed(0)}%)',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                          backgroundColor: Colors.grey.shade200,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            r.isMe ? const Color(0xFF4A6B22) : Colors.blueGrey,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  ref.read(raidProvider.notifier).exitRaidBattle();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black87,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('대기실로 돌아가기'),
              ),
            ],
          ),
        );
      },
    );
  }
}