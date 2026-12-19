# sso_cli (TEST TOOLS)

Plays the super app from the terminal against Gudea (the Node test server in
`tool/test_backends/gudea_auth_server`, or UAT): `bin/sso_flow.dart` runs
login with a DPoP proof, consent and the code request; `bin/dpop_proof.dart`
makes one proof. Usage is at the top of each file.
