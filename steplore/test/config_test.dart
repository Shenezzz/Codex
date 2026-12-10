import 'package:flutter_test/flutter_test.dart';
import 'package:steplore/config.dart';

void main() {
  const url = 'https://test.supabase.co';
  const key = 'sb_publishable_unit_test';

  test('accepts an HTTPS project with a publishable key', () {
    expect(const AppConfig(url, key).isValid, isTrue);
  });

  test('rejects missing, unsafe and template project URLs', () {
    for (final invalid in [
      '',
      'http://example.org',
      'https://your-project.supabase.co',
      'https://user@host',
      'https://example.org/path',
    ]) {
      expect(AppConfig(invalid, key).isValid, isFalse);
    }
  });

  test('rejects placeholders, legacy JWTs and secret keys', () {
    for (final invalid in [
      '',
      'sb_publishable_replace_me',
      'eyJ.test.jwt',
      'sb_secret_example',
    ]) {
      expect(AppConfig(url, invalid).isValid, isFalse);
    }
  });
}
