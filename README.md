# OASKit

**OpenAPI for Objective-C**, on **macOS and Linux (GNUstep)** and Windows.
An OpenAPI 3.1 description, in JSON or YAML, is edited in UDCode, tried
against the service from the editor, and turned into an Objective-C client
when the app is built.

| Part | What it is |
|---|---|
| `OASKit` | The OpenAPI document as objects: paths, operations, parameters, JSON Schema 2020-12 schemas, security schemes, `$ref`s. Read from JSON or YAML once; written when asked. Its operations, called with values, become `OASRuntime` requests. |
| `OASRuntime` | The library the generated code links: requests built from parameters in every OpenAPI style and a JSON, form or multipart body; `OASClient` sends them with a service's credentials, sends again what may be, and answers responses whose errors read `problem+json`; an observer sees every exchange. |
| Credentials | Named, reusable credentials chosen per service, as n8n has them: API keys, Basic, Digest, Bearer, custom headers, OAuth 1.0a, OAuth 2 (authorization code with PKCE, client credentials, password, device code, implicit, refresh), OpenID Connect, client certificates, AWS Signature V4, signed JWTs. Secrets are kept in the Keychain (on GNUstep, a file only the user can read), never in the description or the project. |
| `oas-gen` | Generates, at build time, a model class per schema and a client class with a method per `operationId`; `oaskit.make` and an Xcode build rule run it. |
| API Workbench | The UDCode extension: the description's outline and inspectors, services and credentials, requests built and sent from the editor (`.oasreq`), their answers, curl, the wire log. |

Design: [docs/DESIGN.md](docs/DESIGN.md).

## Building

| Platform | Build | Tests |
|---|---|---|
| Linux, Windows (GNUstep; GnuTLS, libcurl) | `make` | `make check` |
| macOS, iOS | `make -f Makefile.apple` (OASRuntime.xcframework, OASKit.xcframework) | `make -f Makefile.apple check` |

The Xcode project is generated: `python3 .tools/genxcodeproj.py`.

## Licence

LGPL-2.1-or-later ([LICENSE](LICENSE)). YAML is read with
[libyaml](https://github.com/yaml/libyaml) 0.2.5 (ThirdParty/libyaml),
© Kirill Simonov and Ingy döt Net, MIT licence.
