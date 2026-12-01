import 'package:flutter_riverpod/legacy.dart';
import '../../../core/storage/secure_storage.dart';
import '../models/auth_user.dart';
import '../repositories/auth_repository.dart';

class AuthState {
  final AuthUser? user;
  final bool isLoading;
  final int clientFailCount;
  final bool isAccountLocked;
  final String? errorMessage;

  const AuthState({
    this.user,
    this.isLoading = false,
    this.clientFailCount = 0,
    this.isAccountLocked = false,
    this.errorMessage,
  });

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    AuthUser? user,
    bool clearUser = false,
    bool? isLoading,
    int? clientFailCount,
    bool? isAccountLocked,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
      clientFailCount: clientFailCount ?? this.clientFailCount,
      isAccountLocked: isAccountLocked ?? this.isAccountLocked,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    ref.watch(authRepositoryProvider),
    ref.watch(secureStorageProvider),
  );
});

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository _repo;
  final SecureStorageService _storage;

  AuthNotifier(this._repo, this._storage) : super(const AuthState()) {
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final session = await _storage.getAuthSession();
    if (session['token'] != null && session['userId'] != null) {
      state = state.copyWith(
        user: AuthUser(
          userId: int.parse(session['userId']!),
          nickname: session['nickname'] ?? '러너',
          role: session['role'] ?? 'USER',
        ),
      );
    }
  }

  Future<bool> login(String email, String password) async {
    if (state.isAccountLocked) return false;

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final data = await _repo.login(email: email, password: password);
      final user = AuthUser.fromJson(data);

      await _storage.saveAuthSession(
        token: data['token'] as String,
        userId: user.userId,
        nickname: user.nickname,
        role: user.role,
      );

      state = state.copyWith(
        user: user,
        isLoading: false,
        clientFailCount: 0,
        isAccountLocked: false,
      );
      return true;
    } on AuthException catch (e) {
      final nextFail = e.failCount ?? (state.clientFailCount + 1);
      final locked = e.isLocked || nextFail >= 5;
      state = state.copyWith(
        isLoading: false,
        clientFailCount: nextFail,
        isAccountLocked: locked,
        errorMessage: locked
            ? '로그인 5회 이상 실패하여 계정이 잠겼습니다. 관리자에게 문의하거나 잠시 후 다시 시도하세요.'
            : '${e.message} (실패 횟수: $nextFail/5)',
      );
      return false;
    }
  }

  Future<void> logout() async {
    await _storage.clearAll();
    state = const AuthState();
  }
}