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
| Import, export | Postman collections and environments, Insomnia exports, HAR recordings and curl commands made into an OpenAPI 3.1 description, request files and credentials (`OASCollection`); a description and its requests written as a Postman collection. |
| `oas-gen` | Generates, at build time, a model class per schema and a client class with a method per `operationId`; `oaskit.make` and an Xcode Run Script phase run it. |
| API Workbench | The UDCode extension: the description's outline and inspector, services and credentials, requests built and sent from the editor (`.oasreq`), their answers, curl, the wire log, import and export. Its use: [docs/UDCODE.md](docs/UDCODE.md). |

Design: [docs/DESIGN.md](docs/DESIGN.md).

## Building

| Platform | Build | Tests |
|---|---|---|
| Linux, Windows (GNUstep; GnuTLS, libcurl) | `make` | `make check` |
| macOS, iOS | `make -f Makefile.apple` (OASRuntime.xcframework, OASKit.xcframework) | `make -f Makefile.apple check` |

UDCode's API Workbench extension is built, and its tests run, where UDCode's
SDK (`.github/pins.env`'s `UDCODEKIT_VERSION`) is installed on GNUstep, or
on a Mac is in `.deps` (gnustep-release-actions' `scripts/deps.sh apple`);
`Scripts/udcx.sh <version> <dir>` packages it.

The Xcode project is generated: `python3 .tools/genxcodeproj.py`.
`make install` puts oas-gen in the tools and `oaskit.make` beside
gnustep-make's own; `make -f Makefile.apple install DESTDIR=<dir>` puts it in
`<dir>/bin`, with the macOS frameworks it loads in `<dir>/Frameworks`.

## A client, generated

`oas-gen -prefix PS -o DIR Petstore.yaml` writes `DIR/Petstore.h` and
`DIR/Petstore.m`: a class per object schema (`PSPet`, read with
`+fromJSON:error:` and written with `-JSONObject`) and `PSPetstoreClient`,
whose methods are the operations:

```objc
PSPetstoreClient *store = [[PSPetstoreClient alloc] initWithBaseURL:nil];   // the first server

[store.service setCredential:key forScheme:@"apiKey"];
NSArray<PSPet *> *pets = [store listPetsWithLimit:@10 error:&error];
[store showPetByIdWithPetId:@"7" completion:^(PSPet *pet, OASHTTPResponse *response, NSError *error) { … }];
[store showPetByIdWithPetId:@"7" target:self action:@selector(petDidLoad:error:)];   // on the main thread
OASRequest *request = [store createPetRequestWithBody:pet error:&error];   // built, not sent
```

What it cannot generate in full fails the build, with the description's
line. In a gnustep-make project:

```make
TOOL_NAME = petshop
petshop_OBJC_FILES = main.m
petshop_OPENAPI_FILES = Petstore.yaml
petshop_OPENAPI_PREFIX = PS
petshop_TOOL_LIBS += -lOASRuntime
include $(GNUSTEP_MAKEFILES)/oaskit.make
include $(GNUSTEP_MAKEFILES)/tool.make
```

In Xcode, a Run Script phase before Compile Sources, its input files the
description and its output files `$(DERIVED_FILE_DIR)/Petstore.h` and
`.m`, with `$(DERIVED_FILE_DIR)/Petstore.m` in Compile Sources:

```sh
oas-gen -prefix PS -o "$DERIVED_FILE_DIR" "$SRCROOT/Petstore.yaml"
```

## Licence

LGPL-2.1-or-later ([LICENSE](LICENSE)). YAML is read with
[libyaml](https://github.com/yaml/libyaml) 0.2.5 (ThirdParty/libyaml),
© Kirill Simonov and Ingy döt Net, MIT licence.
