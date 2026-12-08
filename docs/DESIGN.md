# Design

OASKit's objects are designed by their responsibilities, after Wirfs-Brock
and Wilkerson: each object has a role, knows some things, decides some
things, does some things, and works with a few others. This document has the
roles, where each kind of responsibility goes, and a card for each main
object.

There are two libraries. **OASRuntime** is what a generated client links:
requests, their parameters, the transport, credentials and secrets, the
client. **OASKit** is the description as objects, read and written, and
links OASRuntime to call a description's operations.

## Roles

| Role | Here |
|---|---|
| **Information holder** | `OASOperation`, `OASParameter`, `OASSchema`, `OASSecurityScheme`, `OASNode` (the carrier); `OASRequest`, `OASHTTPResponse`, `OASAuthScheme`, `OASService`, `OASExchange`. |
| **Structurer** | `OASDocument`: the description's objects and the links between them. |
| **Service provider** | `OASReader`, `OASWriter`, `OASValidator`, `OASGenerator`, the credentials (`OASCredential`'s subclasses). |
| **Coordinator** | `OASClient` (a request's way out and its answer back), `OASEditor` (an editing session). |
| **Controller** | The extension's view controllers decide nothing: they show `OASEditor`'s model and send its commands. |
| **Interfacer** | `OASYAMLParser`, `OASJSONParser`, `OASWriter` (JSON, YAML), the transport (`OASTransport`: HTTP), `OASSecretStore` (where secrets are kept), `OASLoopbackListener` (a sign-in's redirect). |

## Where responsibilities go

- **The model is the objects.** A description is read once, when it is
  opened, into `OASDocument`'s objects. Every change is made to them alone;
  nothing is written to the text and nothing is read again while editing.
  JSON or YAML is written only when asked for: saving, or while a text tab
  shows the document (UDCode's `UDCustomDocument`).
- **The text's layout** is kept by the carrier: the tree of nodes the parser
  made, each with its range in the source. A map entry owns its lines and
  the comment lines just above its key, at the key's column, and the comment
  after its value. The writer pushes the changed objects into the carrier
  and copies every unchanged node that is still in its place from the
  source, so comments, quoting, flow style and indentation stay; only what
  changed is written afresh. Keys that are not OpenAPI's (`x-…`, unknown
  ones) stay where they were.
- **Every change** to an object goes through `-setValue:forField:`: the
  object tells the journal, then marks itself changed. Each class's fields
  (its key in the text, its kind, the class of its objects) are a table on
  the class.
- **Undo** puts objects' states back: `OASJournal` keeps the states of what
  a step touched, before and after, and undo and redo restore them. A state
  includes the object's carrier node, so text written after an undo is the
  text that was there before the change.
- **A fact about one object, or a decision it can make alone,** is a method
  of its class: an operation builds its request from values, a schema
  validates a value, a credential signs a request.
- **Making, finding and removing** is the owning structure's:
  `OASDocument` makes paths, operations and schemas, finds them by
  `operationId`, path and method, or name, and says what goes with a
  removed one (the `$ref`s to it).
- **Secrets** are only the secret store's (`OASSecretStoring`): the
  Keychain, or on GNUstep a property list only the user can read; UDCode's
  in the editor. A credential's property list has its settings and never
  its secrets.
- **What the system does** (hashes, HMAC, signing with a key, random
  bytes, the Keychain, HTTP with a client certificate) is behind
  `OASSystem…` functions, one implementation per system: `apple/`
  (CommonCrypto, Security, NSURLSession) and `gnustep/` (GnuTLS, libcurl).
  Nothing outside them asks which system it is on.
- **Free C functions** only for value arithmetic: parameter style
  serialization, percent-encoding, a JSON value read as a model's
  (`OASJSONString`, `OASJSONDate`, …) and written back.

## Cards

### OASDocument — structurer

- **Knows:** the description's info, servers, paths, operations, components
  (schemas, parameters, responses, request bodies, security schemes), the
  security requirements; the format it was read from.
- **Decides:** whether a name or `operationId` is free; what a removal takes
  with it.
- **Does:** makes, finds and removes its objects; resolves `$ref`s.
- **Collaborates with:** `OASReader`, `OASWriter`, `OASJournal`.

### OASYAMLParser, OASJSONParser — interfacers

- **Know:** YAML 1.2 (through libyaml's events) and JSON.
- **Decide:** a plain scalar's type, by YAML 1.2's core schema; the source's
  indent step.
- **Do:** text into the carrier, with each node's range, start, comments and
  style; an alias into a copy of its anchor's node.
- **Collaborate with:** `OASNode`, `OASSource`.

### OASReader, OASWriter — service providers

- **Know:** each class's fields.
- **Decide:** what in the carrier is not OpenAPI 3.0 or 3.1 (a problem with
  its line and column); where a new key goes (the specification's order).
- **Do:** the carrier into an `OASDocument`'s objects, once; the objects
  back into the carrier and the carrier into JSON or YAML, when asked.
- **Collaborate with:** `OASDocument`, `OASNode`.

### OASNode — information holder

- **Knows:** its kind (scalar, map, list), its scalar's text and style, its
  entries and those it was read with, its range and position in the
  source, its comments, whether it is flow style.
- **Decides:** whether it can be copied from the source as it is.
- **Collaborates with:** `OASSource` (lines and columns).

### OASValidator — service provider

- **Decides:** what in a document breaks OpenAPI's rules: required fields,
  duplicate `operationId`s, `$ref`s that resolve to nothing, path
  parameters not declared.
- **Collaborates with:** `OASDocument`.

### OASSchema — information holder

- **Knows:** a JSON Schema 2020-12 schema: type, properties, items,
  composition, constraints, format, `$ref`.
- **Decides:** whether a value conforms.
- **Does:** gives a sample value (the editor's request body).
- **Collaborates with:** `OASDocument` (references).

### OASOperation — information holder

- **Knows:** its path and method, `operationId`, parameters, request body,
  responses, security requirements.
- **Decides:** whether a set of values is enough to call it.
- **Does:** builds an `OASRequest` from values and a body; gives its
  parameters with its path item's, its security, its servers.
- **Collaborates with:** `OASSchema`, `OASRequest`.

### OASRequest — information holder

- **Knows:** method, path template, `operationId`, the security
  requirements; the path's values, the query, headers, cookies, body.
- **Decides:** whether a value fits its parameter's style (OpenAPI's
  matrix, label, form, simple, space- and pipe-delimited, deepObject).
- **Does:** gives its URL against a server, its `NSURLRequest`, and the
  request as curl.

### OASAuthScheme — information holder

- **Knows:** a security scheme as the runtime has it: API key (name, where),
  HTTP (its scheme), OAuth 2 (its flows), OpenID Connect (its discovery
  URL), mutual TLS.

### OASCredential — service provider

One subclass per type: API key, Basic, Digest, bearer token, custom
headers, OAuth 2, OpenID Connect, OAuth 1.0a, client certificate, AWS
Signature V4, JWT.

- **Knows:** its name, identifier and settings; the names of its secrets.
- **Decides:** whether it can serve a security scheme; whether its token
  needs refreshing; whether a refused request should be sent again.
- **Does:** authorizes a request (headers, query, cookie, signature,
  client certificate); answers a Digest challenge; signs in and refreshes
  (OAuth 2: the system browser and a loopback redirect, with PKCE; or the
  device flow; or client credentials and password without the user).
- **Collaborates with:** `OASSecretStoring`, the transport (token
  endpoints), `OASLoopbackListener`.

### OASService — information holder

- **Knows:** the base URL, the description's schemes by name, the
  credential chosen for each, the headers every request carries, the
  transport.

### OASClient — coordinator

- **Knows:** its service, its retry policy, its observer (the wire log).
- **Decides:** which security requirement it can meet; whether an answer is
  sent again (a credential authorized anew after 401; 429 and 503 after
  Retry-After; a failed connection of an idempotent request).
- **Does:** sends a request with the credentials its security asks for;
  answers an `OASHTTPResponse` (its `statusError` reads `problem+json`) or
  why there is none; tells its observer of each exchange.
- **Collaborates with:** `OASService`, `OASRequest`, `OASCredential`, the
  transport.

### OASExchange, the transport — information holder, interfacer

- **Know:** a request on its way, the certificate to present, and once it
  is done its response, body or error.
- **Do:** the system's transport sends it (NSURLSession; libcurl on
  GNUstep), presenting the client certificate when the service asks.

### OASGenerator — service provider

- **Knows:** the description, the client's name and the class prefix.
- **Decides:** the Objective-C name and type of each schema, property,
  operation and parameter: an object schema (or an `allOf`) is a model
  class, its first `allOf` model the superclass; a component schema is one
  class wherever it is referred to, so a schema may hold itself; the media
  type each operation sends and the answer it reads.
- **Does:** makes the text of one header and one implementation: a model
  class per object schema, which reads itself from JSON (saying where a
  value is wrong), writes itself back, copies and compares; and a client
  class with the servers, the security schemes, and per operation a method
  that builds its `OASRequest`, one that sends it and waits, and one that
  calls back. What it cannot make in full (a `$ref` to another file, a
  per-part encoding, a style the place cannot carry, two operations of one
  name, schemas that extend each other in a circle) is a problem, with its
  line, and then it makes nothing; `oas-gen` prints the problems as a
  compiler does and exits 1.
- **Collaborates with:** `OASDocument`, `OASCalling` (an operation's
  parameters and security, a scheme's `OASAuthScheme`). Its types
  (`OASGenType`) each know their declaration and how a value of them is
  read from JSON and written back.

### OASEditor — coordinator

- **Knows:** the document, the selection, the journal, the problems.
- **Does:** runs each command on the model as one journalled step; posts one
  change notice per step; gives the text when the document is asked for it.
- **Collaborates with:** `OASDocument`, `OASJournal`, `OASValidator`, the
  extension's view controllers.

### OASJournal — service provider

- **Knows:** the states, before and after, of the objects each step touched.
- **Does:** undo and redo by putting those states back.
- **Collaborates with:** `OASDocument`, `OASEditor`.
