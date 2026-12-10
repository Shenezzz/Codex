class AppConfig {
  const AppConfig(this.url, this.publishableKey);

  const AppConfig.fromEnvironment()
    : url = const String.fromEnvironment('SUPABASE_URL'),
      publishableKey = const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  final String url;
  final String publishableKey;

  bool get isValid {
    final uri = Uri.tryParse(url);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.host != 'your-project.supabase.co' &&
        uri.userInfo.isEmpty &&
        (uri.path.isEmpty || uri.path == '/') &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        publishableKey != 'sb_publishable_replace_me' &&
        RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(publishableKey);
  }
}
