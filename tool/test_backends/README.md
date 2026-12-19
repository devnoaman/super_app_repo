# Gudea SSO test servers (Node.js)

**TEST ONLY. Not for production.** Two small servers that act out the mini app
single sign-on (SSO), written as reference code the backend team can read and
copy from:

Each server lives in its own folder, with its own `package.json`, start
script and tests, and runs on its own:

| Folder | Plays | Port | Main file |
|---|---|---|---|
| [`gudea_auth_server/`](gudea_auth_server) | the Gudea backend (login, DPoP, consent, code, token, userinfo) | 8081 | [`src/gudea-auth-server.js`](gudea_auth_server/src/gudea-auth-server.js) |
| [`events_backend/`](events_backend) | one mini app's own backend | 8082 | [`src/events-backend.js`](events_backend/src/events-backend.js) |
| [`e2e/`](e2e) | the whole handoff across both, over real HTTP (36 tests) | | [`handoff.test.js`](e2e/handoff.test.js) |

Each server folder keeps its own copy of `src/common.js` (small helpers), so
it can be read and copied on its own.

Every security check is its own numbered step with a comment in plain words
and the standard it comes from (RFC 9449 for DPoP, RFC 7636 for PKCE, and so
on). Everything is kept in memory and reset on restart.

The only dependency is [`jose`](https://github.com/panva/jose) (JWT signing and
checking). Everything else is plain Node.

## Run it

Needs Node.js 20 or newer.

```sh
# Gudea auth server on :8081
cd tool/test_backends/gudea_auth_server
npm install
npm start          # options: --port --client-id --mini-app-origin --events-url
npm test           # this server on its own

# Events backend on :8082 (another terminal)
cd tool/test_backends/events_backend
npm install
npm start          # options: --port --gudea-issuer --client-id
npm test

# The whole handoff, both servers in one process (36 tests)
cd tool/test_backends/e2e
npm test
```

`TEST_BACKENDS=1 tool/dev_mini_app.sh` starts both servers, the dev mini app
and the super app pointed at them. The super app signs in as the demo user.

Demo login: `POST http://localhost:8081/api/v1/auth/login` with
`{"phone": "07700000000", "password": "demo-password"}`
(a second user: `07800000000`, same password).

## The flow in one picture

```mermaid
sequenceDiagram
    participant P as Super app (phone)
    participant G as Gudea auth server
    participant F as Mini app frontend
    participant E as Mini app backend (Events)
    P->>G: POST /api/v1/auth/login (phone, password, DPoP proof)
    G-->>P: user.token (dpop_bound: true)
    F->>E: POST /api/v1/auth/super-app/start
    E-->>F: loginId, codeChallenge, nonce (verifier stays on E)
    F->>P: please sign me in (challenge, nonce)
    P->>G: POST /api/v1/oauth/mini-app/consent (token + DPoP proof)
    P->>G: POST /api/v1/oauth/mini-app/code (token + DPoP proof)
    G-->>P: one-time code (60 s)
    P->>F: code
    F->>E: POST /api/v1/auth/super-app/complete (loginId, code)
    E->>G: POST /api/v1/oauth/token (code, verifier, signed client assertion)
    G-->>E: ID token (who the user is)
    E-->>F: Events' own session
```

## Endpoints

**Gudea auth server** (issuer `http://localhost:8081`)

| Method and path | What it does |
|---|---|
| `GET /.well-known/openid-configuration` | Discovery: where everything is |
| `GET /api/v1/oauth/jwks` | Gudea's public signing keys |
| `POST /api/v1/auth/login` | Super app login (phone + password). With a `DPoP` header the key is recorded on the token |
| `POST /api/v1/auth/logout` | Super app logout: ends the session, tells mini apps (back-channel logout) |
| `POST /api/v1/auth/dpop-bind` | Records the phone's key on a token from an old login (no new login needed) |
| `POST /api/v1/oauth/mini-app/consent` | Records what the user agreed to share (needs DPoP proof) |
| `DELETE /api/v1/oauth/mini-app/consent/{clientId}` | User disconnects a mini app (needs DPoP proof) |
| `POST /api/v1/oauth/mini-app/code` | Issues the one-time code (needs DPoP proof) |
| `POST /api/v1/oauth/token` | Code redeem (Flow A), refresh, token exchange (Flow B) |
| `GET /api/v1/oauth/userinfo` | Profile for a Flow A access token |

SSO endpoints answer a valid token that has no recorded key with `401`,
body `{"error":"invalid_token","error_description":"token not bound to a key","dpop_bind_required":true}`
and `WWW-Authenticate: DPoP error="invalid_token", ...`. That flag is the app's
only signal to call `/api/v1/auth/dpop-bind` once and retry once. An unknown or
expired token gets a plain `401 invalid_token` with no flag.

**Events backend** (`http://localhost:8082`)

| Method and path | What it does |
|---|---|
| `GET /.well-known/jwks.json` | Its public key (Gudea checks client assertions with it) |
| `POST /api/v1/auth/super-app/start` | Starts a login: PKCE verifier + nonce kept here |
| `POST /api/v1/auth/super-app/complete` | Redeems the code, checks the ID token, opens a session |
| `POST /api/v1/auth/super-app/backchannel-logout` | Gudea says the user signed out |
| `POST /api/v1/auth/logout` | Sign out of this mini app only |
| `GET /api/v1/me` | The signed-in user |
| `GET /api/v1/token-info` | Accepts a Flow B access token |

## Where to look when porting to Laravel

| Topic | Where |
|---|---|
| DPoP proof check, step by step | `verifyDpopProof` in [`gudea_auth_server/src/dpop.js`](gudea_auth_server/src/dpop.js) |
| Which endpoints need a proof, phase 1 rules | `ssoSession`, `login`, `dpopBind` in the Gudea server |
| PKCE + nonce on the code request | `issueCode` steps 6 to 8 |
| Code redeem, one use, replay revokes | `redeemCode` steps 2 to 4 |
| private_key_jwt client check | `authenticateClient` steps a to f |
| Refresh rotation + reuse rule | `refresh` |
| ID token checks on the mini app side | `complete` step 3 in the Events backend |
| Back-channel logout token checks | `backchannelLogout` in the Events backend |

The in-memory `Map`s map to database tables. The comments name the column or
SQL that makes each check safe with a database, for example
`dpop_jkt` (nullable) on `personal_access_tokens`, and
`UPDATE ... WHERE used_at IS NULL` for one-time codes.

## Words used

- **DPoP** (RFC 9449): the phone keeps a private key. Each SSO call carries a
  fresh signed note (a "proof") made with it. The server stores the key's
  fingerprint (**jkt**) on the login token, so a copied token is useless
  without the phone.
- **PKCE** (RFC 7636): the mini app backend keeps a random secret (the
  **verifier**) and sends only its SHA-256 (the **challenge**). Only the
  holder of the verifier can redeem the code.
- **Nonce**: a random value the mini app backend makes; Gudea puts it in the
  ID token so the backend knows the token belongs to the login it started.
- **Client assertion / private_key_jwt** (RFC 7523): the mini app backend
  proves who it is by signing a short JWT with its own private key.
- **ID token**: a signed JWT from Gudea that says who the user is, for one mini
  app only.
- **Back-channel logout**: Gudea calls the mini app backend directly when the
  user signs out of the super app.

## Command-line client (Dart)

[`tool/sso_cli`](../sso_cli) plays the super app from the terminal:
`sso_flow.dart` (login with a proof, consent, code) and `dpop_proof.dart`
(one proof). Against the local server:

```sh
cd tool/sso_cli
export GUDEA_LOGIN_BODY='{"phone":"07700000000","password":"demo-password"}'
dart run bin/sso_flow.dart --login-url http://localhost:8081/api/v1/auth/login \
  --api http://localhost:8081/api/v1 --client-id dev-mini-app \
  --origin http://localhost:55414
```

The app's tests use these servers too: `GudeaAuthProvider`'s tests start
`gudea_auth_server`, and `super_app_dpop`'s tests check proofs with its
`src/dpop.js`.

## What changed from the old Dart test servers

- Paths carry `/api/v1`, like the real backend. Discovery stays at
  `/.well-known/openid-configuration`.
- `POST /test/session` is replaced by the real-looking login,
  `POST /api/v1/auth/login {"phone", "password"}` (token at `user.token`).
- The Dart servers are gone. The Flutter app's `GudeaAuthProvider`, the camera
  mini app's `EventsApi` and `tool/dev_mini_app.sh` use these servers. The app
  signs in with `GudeaPasswordLogin` and binds old tokens with
  `/api/v1/auth/dpop-bind`.

## بالعربي (مختصر)

هذي سيرفرات **للتجربة فقط**، مكتوبة بـ Node.js حتى فريق الباكند (Laravel)
يكدر يقرا الكود وينقل منه مباشرة. كل فحص أمني مكتوب كخطوة مرقمة، ويمه تعليق
بسيط يشرح شنو يسوي ورقم المعيار (RFC) اللي جاي منه.

- **التشغيل:** كل سيرفر بفولدره: `gudea_auth_server` (على 8081) و
  `events_backend` (على 8082). بكل فولدر `npm install` بعدين `npm start`.
- **الاختبارات:** `npm test` بكل فولدر، والـ handoff الكامل بـ `e2e` (36 اختبار).
- **تسجيل الدخول التجريبي:** الرقم `07700000000` والباسورد `demo-password`.
- **أهم ملف للنقل:** `src/dpop.js` فيه فحص الـ DPoP خطوة بخطوة، و
  `src/gudea-auth-server.js` فيه كل الـ endpoints.
- **DPoP بكلمتين:** التلفون عنده مفتاح سري ما يطلع منه. ويه كل طلب SSO يرسل
  "إثبات" موقّع بهذا المفتاح. السيرفر يحفظ بصمة المفتاح (jkt) ويه التوكن، فلو
  أحد سرق التوكن وحده ما يكدر يستخدمه.
- **PKCE بكلمتين:** باكند الميني آب يحتفظ بسر (verifier) ويرسل بس الهاش مالته.
  الكود ما ينصرف إلا لمن عنده السر، فلو انسرق الكود ما يفيد.
