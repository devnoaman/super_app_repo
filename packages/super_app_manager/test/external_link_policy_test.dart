import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_manager/src/utils/external_link_policy.dart';

void main() {
  final policy = ExternalLinkPolicy(
    Uri.parse('https://emenu.gudea.gov.iq/app/'),
  );
  bool ext(String url) => policy.isExternal(Uri.parse(url));

  test('same host and subdomains stay inside', () {
    expect(ext('https://emenu.gudea.gov.iq/app/#/events'), isFalse);
    expect(ext('https://emenu.gudea.gov.iq/other'), isFalse);
    expect(ext('https://cdn.emenu.gudea.gov.iq/x.png'), isFalse);
    expect(ext('HTTPS://EMENU.GUDEA.GOV.IQ/'), isFalse);
  });

  test('in-page schemes stay inside', () {
    expect(ext('about:blank'), isFalse);
    expect(ext('blob:https://emenu.gudea.gov.iq/1234'), isFalse);
    expect(ext('data:text/html,hi'), isFalse);
  });

  test('other hosts and app schemes are external', () {
    expect(ext('https://www.google.com/maps'), isTrue);
    expect(ext('https://gudea.gov.iq/'), isTrue);
    expect(ext('https://evilemenu.gudea.gov.iq.attacker.com/'), isTrue);
    expect(ext('tel:+9647700000000'), isTrue);
    expect(ext('mailto:a@b.c'), isTrue);
    expect(ext('whatsapp://send?text=hi'), isTrue);
  });

  test('leaving https on the same host is external', () {
    expect(ext('http://emenu.gudea.gov.iq/app/'), isTrue);
  });

  test('localhost dev server', () {
    final dev = ExternalLinkPolicy(Uri.parse('http://localhost:55414'));
    expect(dev.isExternal(Uri.parse('http://localhost:55414/#/x')), isFalse);
    expect(dev.isExternal(Uri.parse('https://example.com')), isTrue);
  });
}
