String? validateEmail(String? value) {
  final email = value?.trim();
  if (email!.isEmpty) return 'Required';
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
      ? null
      : 'Invalid email';
}
