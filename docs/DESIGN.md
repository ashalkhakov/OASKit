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
| **Information holder** | `OASOperation`, `OASParameter`, `OASSchema`, `OASSecurityScheme`, `OASNode` (the carrier); `OASRequest`, `OASHTTPResponse`, `OASAuthScheme`, `OASService`, `OASExchange`, `OASCredentialField`; `OASRequestFile`, `OASCollection` (another tool's requests), `OASImport`. |
| **Structurer** | `OASDocument`: the description's objects and the links between them. |
| **Service provider** | `OASReader`, `OASWriter`, `OASValidator`, `OASGenerator`, `OASDescriber` (a collection into a description), the Postman writer, the credentials (`OASCredential`'s subclasses). |
| **Coordinator** | `OASClient` (a request's way out and its answer back), `OASEditor` (an editing session). |
| **Controller** | The extension's view controllers decide nothing: they show `OASEditor`'s model and send its commands. |
| **Interfacer** | `OASYAMLParser`, `OASJSONParser`, `OASWriter` (JSON, YAML), the transport (`OASTransport`: HTTP), `OASSecretStore` (where secrets are kept), `OASLoopbackListener` (a sign-in's redirect), `OASCollection`'s readers (Postman, Insomnia, HAR, curl). |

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
  removed one (the `$ref`s to it). An object adds what its fields hold
  (`-addObjectInField:`), takes itself out of its owner (`-remove`) and
  renames its own map entry (`-renameTo:`); a component's and a path's
  renaming are the document's, which carries the `$ref`s along.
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

### OASObject — information holder

- **Knows:** its fields' values, its owner and where it is in it (the
  field, its key in a map), its pointer, where it was read; what it is
  called there (`-label`), its kind's name, itself in a line
  (`-synopsis`: where it refers, its summary, title or type).
- **Decides:** which of its fields can take a new object; whether it can
  be removed.
- **Does:** sets a field (telling the journal); adds a new object to a
  field; removes itself; renames its map entry.
- **Collaborates with:** `OASJournal`, its owner, `OASDocument`.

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

- **Knows:** its name, identifier and settings; its type's fields
  (`OASCredentialField`: each one's label, kind, hint, example, whether it
  is needed, whether it is secret, its choices); a field's value.
- **Decides:** what is wrong with a field's value (needed and missing, not
  a number or URL or choice, missing for the algorithm or flow chosen,
  claims that are not a JSON object, a header name that is not one);
  whether it can serve a security scheme; whether its token needs
  refreshing; whether a refused request should be sent again.
- **Does:** makes a draft of itself to edit (its secrets in memory),
  of the same type or another (the fields both have carried over), and
  moves a draft's secrets to a store; authorizes a request (headers,
  query, cookie, signature, client certificate); answers a Digest
  challenge; signs in and refreshes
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
  why there is none, to a block or to a target's action (on the main
  thread); tells its observer of each exchange.
- **Collaborates with:** `OASService`, `OASRequest`, `OASCredential`, the
  transport.

### OASExchange, the transport — information holder, interfacer

- **Know:** a request on its way, the certificate to present, the names
  that carry its credentials (an API key's header or query parameter, set
  by the client), and once it is done its response, body or error.
- **Do:** the system's transport sends it (NSURLSession; libcurl on
  GNUstep), presenting the client certificate when the service asks; the
  exchange gives its transcript, the request and response as they went,
  credentials hidden.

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
  that builds its `OASRequest`, one that sends it and waits, one that
  calls a block back, and one that sends a target its action. What it cannot make in full (a `$ref` to another file, a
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

### OASRequestFile — information holder

- **Knows:** an `.oasreq`: the service and the `operationId` it names, the
  parameters' values as typed, the body's media type and text; its text
  (JSON, keys sorted).
- **Does:** sets itself up for an operation (its parameters' samples, a
  sample body of its first media type); makes its request of a
  description, values read as their schemas' types, saying which required
  one is missing.
- **Collaborates with:** `OASOperation`, `OASSchema` (`-valueOfText:`,
  `-sampleValue`).

### OASCollection — information holder

- **Knows:** another tool's requests as it keeps them (`OASCapturedRequest`:
  folders, method, URL with `{{variables}}` as written, query, headers,
  path variables, body or form fields, way of signing in, kept answers),
  its variables (secret or not), its folders' descriptions.
- **Decides:** what format some bytes are (Postman collection or
  environment, Insomnia export, HAR, curl command) and what a file asks to
  choose (a recording's host, an Insomnia environment).
- **Does:** reads each format (its class methods): Postman v2.0 and v2.1
  with inherited auth; Insomnia v4, its environment over the base one; a
  HAR's fetch and XHR requests to one host, transport headers left out; a
  curl command line as a shell splits it. What cannot be imported (a file
  sent, a template tag, an option curl has that it does not know) is an
  error, never left out.
- **Collaborates with:** `OASDescriber` (through `-importAsService:…` and
  `-importIntoDocument:…`).

### OASDescriber — service provider

- **Knows:** the collection, the description it makes or adds to, the
  variables by name, the schemes and credentials made so far, the problems.
- **Decides:** each request's server and path template (`:name`,
  `{{name}}` of an id, `{name}`; in a recording, numbers and UUIDs), the
  operation it is (one there is whose path matches, else one added), each
  value's place (a parameter's example, or a secret's scheme), the security
  scheme for each way of signing in, the server most requests go to, the
  security most operations share.
- **Does:** makes the operations, parameters, bodies' and answers' schemas
  (from their examples, merged), tags from folders, security schemes, a
  credential per scheme (secrets in memory) and a request file per request;
  gives them as an `OASImport`, or every problem as one error and nothing.
- **Collaborates with:** `OASCollection`, `OASDocument`, `OASCredential`,
  `OASRequestFile`.

### OASImport, OASNamedRequest — information holders

- **Know:** a collection made into a description: the description, the
  URL its requests go to, its request files and where each goes under the
  service's folder, a credential by security scheme.

### OASDocument (OASPostman) — service provider

- **Does:** writes a description as a Postman v2.1 collection: a folder per
  tag, an item per request file (else per operation, its samples in it), the
  base URL a variable, each security scheme as Postman signs in, its
  secrets empty variables.
- **Collaborates with:** `OASRequestFile`, `OASSecurityScheme`.

## API Workbench, the UDCode extension

The extension (`UDCodeExtension/`, prefix `OASU`) is built as ODataKit's
OData Workbench is, and edits a description as ORMKit's ORM2 extension edits
a model: as UDCode's custom document (`UDCustomDocument`), the model alone
changed, its text written only when it is saved or shown as text.

- **Which files are descriptions:** a `.yaml`, `.yml` or `.json` file whose
  top level has `openapi` (or `swagger`, refused with its reason) opens as
  the model; any other is text. View > Open as Text shows a description's
  text.
- **Services** are the project's (`.udcode/settings.json`,
  `"openapiServices"`: a name, the description's path in the project, a
  base URL, a credential's name per security scheme) or the user's (UDCode's
  defaults): never a secret.
- **Credentials** are the user's, named and reused across services and
  projects, as n8n's are: their settings in UDCode's defaults, their secrets
  in UDCode's credential store (the Keychain, the Secret Service, Windows
  Credential Manager) behind `OASSecretStoring`.
- **Requests** are `.oasreq` files, as `.odataq` are: JSON naming the
  service and an `operationId`, the parameters' values and the body; built
  in a builder, sent with Execute or Editor > Run (⌘↩).

### OASUExtension — coordinator

- **Knows:** each window's `OASUServices`.
- **Decides:** whether a file is a description (its custom document) and
  which editor a document gets (the description editor, or the builder for
  an `.oasreq`); the service a new request starts on (the open
  description's, else the navigator's selection's).
- **Does:** gives UDCode the navigator, the bottom area's segment, the
  editors; runs a builder's request on Editor > Run; registers
  `openapi.newRequest` (File › New › File from Template…'s Request), which
  shows `OASUNewRequestSheet` on the window; its Previous runs UDCode's
  New File… (`welcome.showNewFileEntries`) with `openapi.newRequest`.
- **Collaborates with:** `OASUDocument`, `OASUServices`, the view
  controllers.

### OASUDocument — coordinator (UDCustomDocument)

- **Knows:** its URL, its `OASDocument`, its `OASEditor` and undo manager,
  whether it is edited.
- **Does:** reads the description once when opened; saves by writing the
  document's text; gives its text when asked (`-textOfDocument`); takes
  typed text back as one undoable edit (`-applyText:error:`), refusing text
  that does not read; posts `UDCustomDocumentDidChangeNotification` after
  each step.
- **Collaborates with:** `OASDocument`, `OASEditor`, UDCode's file system
  provider.

### OASUServices — structurer

- **Knows:** a window's services (the project's, then the user's), the
  user's credentials, the wire log (every exchange, newest first), the last
  answer.
- **Decides:** where a service or credential is kept; the file a path
  names (from the project's folder, or the home folder when no project is
  open); the folder a new service is suggested in (beside the file it comes
  from when no project is open); the service an `.oasreq` sends to (the one
  it names).
- **Does:** adds, changes and removes services and credentials; reads a
  service's description (from its open document when one is open, so an
  unsaved edit is tried at once); makes a service's `OASService` with its
  credentials; sends a request and posts its answer; signs a credential in
  (the OAuth flows' panel or browser); makes a service of an `OASImport`
  (its description and request files written to a folder, nothing written
  when one is there already; its credentials added, secrets to the store);
  adds a curl command's requests to a service's description (in its editor,
  as one step, when it is open); finds a service's request files and
  writes it as a Postman collection; opens a new request to an operation,
  untitled (the navigator's, the editor's and File › New's New Request).
- **Collaborates with:** `OASService`, `OASClient` (its observer is the wire
  log), `OASCredential`, `OASUSecretStore` (`OASSecretStoring` over UDCode's
  credential store), `OASCollection`, `OASUDocument`.

### OASUAnswer — information holder

- **Knows:** the request sent, its status, headers, body, duration, or why
  there was none; the body as text (JSON indented).

### OASUEditorViewController — controller

- **Shows:** the description's outline (each object under its owner: its
  label, kind and synopsis); the chosen object's inspector in UDCode's
  inspector pane (`UDEditorPanes`); the validator's problems among the
  document's diagnostics (the Issues navigator), each selecting its object.
- **Sends:** each change to `OASEditor` as one step: an object added to a
  field of the chosen one (the element menu's Add, filled with its
  `-addableFields`), a map entry renamed in place, the chosen object
  removed; never to the text. New Request on an operation; Show as Text.

### OASUInspectorViewController — controller

- **Shows:** the chosen object's fields that hold values (text, numbers,
  switches, JSON), each as its kind's control; its objects are the
  outline's.
- **Sends:** a field set from what is typed, as one step of the editor;
  text that is not a value of the field's kind is refused.

### OASUNavigatorViewController — controller

- **Shows:** the window's services, each with its operations by tag
  (method, path, summary), and the credentials.
- **Sends:** add, edit and remove of services and credentials (their sheets:
  `OASUServiceSheet`, `OASUCredentialSheet`); New Request on an operation (an `.oasreq` set
  up from its parameters and a sample body); open the description; Import
  Requests (`OASUImportSheet`; a curl command added to a service opens its
  request); Export to Postman (a save panel).

### OASUBuilderViewController — controller

- **Shows:** an `.oasreq`: the service and operation chosen, a row per
  parameter (its place, whether it is required, its value), the body
  (JSON, or form fields), and the request as it would be sent, or why it
  cannot be yet (a missing required value).
- **Sends:** Execute (and Editor > Run) to `OASUServices`; Show curl (a new
  shell document) and Copy curl (`-[NSURLRequest oas_curlCommand]`).

### OASUServiceSheet, OASUCredentialSheet — controllers

- **Show:** a service's name, description, base URL, the credential for
  each of its description's security schemes, and whether the project
  keeps it; a credential's name, type, and a form of its type's fields
  (an `OASUCredentialFieldRow` each), its problems once adding is tried.
- **Send:** the service or credential typed, or what is missing; a
  credential's draft, its secrets moved to its store when it is added.

### OASUNewRequestSheet — controller

- **Shows:** File › New's options for a request, as Xcode's "Choose options
  for your new file": the window's services, the chosen one's operations,
  and why there is nothing to create (no services, a description that does
  not read, no operations).
- **Sends:** the service and operation chosen; Add Service… to
  `OASUServiceSheet`, the service added to `OASUServices`; Previous to
  its owner, which goes back to the template chooser.

### OASUImportSheet — controller

- **Shows:** a file to import, a Postman environment for it, the host or
  environment it asks to choose, what it holds; or a curl command and the
  service it goes to; the new service's name and folder (as
  `OASUServices` suggests), whether the project keeps it; the problem.
- **Sends:** the collection read to `OASUServices`, as a new service or
  added to one.

### OASUCredentialFieldRow — controller

- **Shows:** one field of a credential: its label, ✱ before it when it is
  needed, the control its kind is entered with (a text field, hidden for
  a secret; a number with its unit; a popup of its choices; several
  lines; a file chosen; a table of headers), its hint as the control's
  tooltip and placeholder (or its example as the placeholder), and its
  problem in red under it, the label red too.
- **Sends:** what is entered, to the credential's draft, as it is
  entered.

### OASUBottomViewController — controller

- **Shows:** Results (the last answer: its status line, headers and body)
  and the Wire Log (every exchange; the chosen one's request and response
  as they went).
