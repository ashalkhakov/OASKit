# OASKit

**OpenAPI for Objective-C**, on **macOS and Linux (GNUstep)** and Windows.
An OpenAPI 3.1 description, in JSON or YAML, is edited in UDCode, tried
against the service from the editor, and turned into an Objective-C client
when the app is built.

| Part | What it is |
|---|---|
| `OASKit` | The OpenAPI document as objects: paths, operations, parameters, JSON Schema 2020-12 schemas, security schemes, `$ref`s. Read from JSON or YAML once; written when asked. |
| `OASClient` | The runtime the generated code uses: requests built from an operation's parameters and body, sent with a service's credentials, retried, answered as values or `problem+json` errors; the wire log and OpenTelemetry spans. |
| Credentials | Named, reusable credentials chosen per service, as n8n has them: API keys, Basic, Digest, Bearer, custom headers, OAuth 1.0a, OAuth 2 (authorization code with PKCE, client credentials, password, device code, refresh), OpenID Connect, client certificates, AWS Signature V4, signed JWTs. Secrets are never kept in the description or the project. |
| `oas-gen` | Generates, at build time, a model class per schema and a client class with a method per `operationId`; `oaskit.make` and an Xcode build rule run it. |
| API Workbench | The UDCode extension: the description's outline and inspectors, services and credentials, requests built and sent from the editor (`.oasreq`), their answers, curl, the wire log. |

Design: [docs/DESIGN.md](docs/DESIGN.md).

## Building

| Platform | Build | Tests |
|---|---|---|
| Linux, Windows (GNUstep) | `make` | `make check` |
| macOS, iOS | `make -f Makefile.apple` (OASKit.xcframework) | `make -f Makefile.apple check` |

The Xcode project is generated: `python3 .tools/genxcodeproj.py`.

## Licence

LGPL-2.1-or-later ([LICENSE](LICENSE)). Request body code is derived from
[CocoaRestClient](https://github.com/mmattozzi/cocoa-rest-client),
© Michael Mattozzi, BSD licence. YAML is read with
[libyaml](https://github.com/yaml/libyaml) 0.2.5 (ThirdParty/libyaml),
© Kirill Simonov and Ingy döt Net, MIT licence.
