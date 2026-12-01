import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../repositories/auth_repository.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _nickCtrl = TextEditingController();

  bool _isEmailVerified = false;
  String? _emailFeedback;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    _nickCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkDuplicate() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _isEmailVerified = false;
        _emailFeedback = '올바른 이메일 형식을 입력하세요.';
      });
      return;
    }

    try {
      final available = await ref.read(authRepositoryProvider).checkEmailDuplicate(email);
      setState(() {
        _isEmailVerified = available;
        _emailFeedback = available ? '사용 가능한 이메일입니다.' : '이미 사용 중인 이메일입니다.';
      });
    } on AuthException catch (e) {
      setState(() {
        _isEmailVerified = false;
        _emailFeedback = e.message;
      });
    }
  }

  Future<void> _submit() async {
    if (!_isEmailVerified) return;
    setState(() => _isSubmitting = true);
    try {
      await ref.read(authRepositoryProvider).signup(
            email: _emailCtrl.text.trim(),
            password: _pwCtrl.text.trim(),
            nickname: _nickCtrl.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('회원가입이 완료되었습니다. 로그인해주세요.')),
      );
      context.pop();
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('회원가입')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _emailCtrl,
                    onChanged: (_) => setState(() {
                      _isEmailVerified = false;
                      _emailFeedback = null;
                    }),
                    decoration: const InputDecoration(
                      labelText: '이메일',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _checkDuplicate,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
                  ),
                  child: const Text('중복 확인'),
                ),
              ],
            ),
            if (_emailFeedback != null) ...[
              const SizedBox(height: 6),
              Text(
                _emailFeedback!,
                style: TextStyle(
                  fontSize: 12,
                  color: _isEmailVerified ? Colors.green.shade700 : Colors.red.shade700,
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _nickCtrl,
              decoration: const InputDecoration(
                labelText: '닉네임',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pwCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: '비밀번호',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: (_isEmailVerified && !_isSubmitting) ? _submit : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: Colors.deepOrange,
              ),
              child: const Text('가입하기'),
            ),
          ],
        ),
      ),
    );
  }
}