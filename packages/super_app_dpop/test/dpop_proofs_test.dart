import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_app_dpop/super_app_dpop.dart';

import 'node_verifier.dart' as server;

Map<String, dynamic> _part(String jwt, int i) =>
    jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(jwt.split('.')[i]))))
        as Map<String, dynamic>;

void main() {
  late SoftwareDpopKey key;
  late DpopProofs proofs;
  final login = Uri.parse('https://uat.gudea.gov.iq/api/v1/auth/login');

  setUp(() {
    key = SoftwareDpopKey();
    proofs = DpopProofs(key);
  });

  test('a login proof passes the test server check', () async {
    final proof = await proofs.proof('POST', login);
    final jkt = await server.verifyDpopProof(
      proof,
      htm: 'POST',
      htu: 'https://uat.gudea.gov.iq/api/v1/auth/login',
    );
    expect(jkt, dpopThumbprint(key));
  });

  test('a resource proof carries ath and passes the check', () async {
    const token = 'abc.def.ghi';
    final uri = Uri.parse('https://gudea-admin.test/api/v1/oauth/mini-app/code');
    final proof = await proofs.proof('post', uri, accessToken: token);
    await server.verifyDpopProof(
      proof,
      htm: 'POST',
      htu: 'https://gudea-admin.test/api/v1/oauth/mini-app/code',
      accessToken: token,
    );
    final ath = _part(proof, 1)['ath'];
    expect(
      ath,
      base64Url.encode(sha256.convert(ascii.encode(token)).bytes).replaceAll('=', ''),
    );
  });

  test('header holds only the public key', () async {
    final h = _part(await proofs.proof('GET', login), 0);
    expect(h['typ'], 'dpop+jwt');
    expect(h['alg'], 'ES256');
    expect((h['jwk'] as Map).keys, unorderedEquals(['kty', 'crv', 'x', 'y']));
  });

  test('every proof has a new jti, so a retry is never a replay', () async {
    final jtis = {
      for (var i = 0; i < 3; i++) _part(await proofs.proof('POST', login), 1)['jti'],
    };
    expect(jtis, hasLength(3));
  });

  test('htu drops query and fragment, keeps a non-default port', () {
    expect(
      DpopProofs.htu(Uri.parse('https://A.example:8443/p/q?x=1#f')),
      'https://a.example:8443/p/q',
    );
    expect(DpopProofs.htu(Uri.parse('https://a.example/p?x=1')), 'https://a.example/p');
  });

  test('iat comes from the clock', () async {
    final p = DpopProofs(key, clock: () => DateTime.utc(2026, 12, 15));
    expect(
      _part(await p.proof('GET', login), 1)['iat'],
      DateTime.utc(2026, 12, 15).millisecondsSinceEpoch ~/ 1000,
    );
  });

  test('a server nonce goes into later proofs for that origin only', () async {
    expect(proofs.rememberNonce(login, 'n1'), isTrue);
    expect(proofs.rememberNonce(login, 'n1'), isFalse);
    expect(_part(await proofs.proof('POST', login), 1)['nonce'], 'n1');
    final other = Uri.parse('https://other.example/x');
    expect(_part(await proofs.proof('POST', other), 1).containsKey('nonce'), isFalse);
  });

  test('thumbprint matches the server', () async {
    expect(dpopThumbprint(key), await server.jwkThumbprint(key.publicJwk));
  });

  test('isProofRejected', () {
    expect(
      DpopProofs.isProofRejected(
        401,
        wwwAuthenticate: 'DPoP error="invalid_dpop_proof", algs="ES256"',
      ),
      isTrue,
    );
    expect(DpopProofs.isProofRejected(400, error: 'use_dpop_nonce'), isTrue);
    expect(
      DpopProofs.isProofRejected(401, wwwAuthenticate: 'DPoP error="invalid_token"'),
      isFalse,
    );
    expect(DpopProofs.isProofRejected(401), isFalse);
  });
}
