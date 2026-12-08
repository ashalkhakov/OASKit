# Design

OASKit's objects are designed by their responsibilities, after Wirfs-Brock
and Wilkerson: each object has a role, knows some things, decides some
things, does some things, and works with a few others. This document has the
roles, where each kind of responsibility goes, and a card for each main
object.

## Roles

| Role | Here |
|---|---|
| **Information holder** | `OASOperation`, `OASParameter`, `OASSchema`, `OASSecurityScheme`, `OASRequest`, `OASResponse`, `OASService`, `OASNode` (the carrier). |
| **Structurer** | `OASDocument`: the description's objects and the links between them. |
| **Service provider** | `OASReader`, `OASWriter`, `OASValidator`, `OASGenerator`, the credentials. |
| **Coordinator** | `OASClient` (a request's way out and its answer back), `OASEditor` (an editing session). |
| **Controller** | The extension's view controllers decide nothing: they show `OASEditor`'s model and send its commands. |
| **Interfacer** | `OASYAMLParser`, `OASJSONParser`, `OASWriter` (JSON, YAML), `OASClient` (HTTP), `OASCredentialProvider` (where secrets are kept). |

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
- **Secrets** are only `OASCredentialProvider`'s: UDCode's credential store
  in the editor, the host's in an app or a server.
- **Free C functions** only for value arithmetic: parameter style
  serialization, percent-encoding.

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
- **Does:** builds an `OASRequest` from values and a server.
- **Collaborates with:** `OASSchema`, `OASRequest`.

### OASRequest — information holder

- **Knows:** method, URL, headers, body.
- **Does:** gives itself as curl.

### OASCredential — service provider

One subclass per type (`OASAPIKeyCredential`, `OASBasicCredential`,
`OASOAuth2Credential`, …).

- **Knows:** its type's settings; the names of its secrets.
- **Decides:** whether it can serve a security scheme; whether its token
  needs refreshing.
- **Does:** authorizes a request (headers, query, signature, client
  certificate); signs in and refreshes (OAuth: the system browser and a
  loopback redirect).
- **Collaborates with:** `OASCredentialProvider`.

### OASClient — coordinator, interfacer

- **Knows:** its service (base URL, credentials), its session, its retry
  policy, the wire log.
- **Decides:** whether an answer is retried.
- **Does:** sends a request with the credentials the operation's security
  asks for; answers an `OASResponse` or an error (`problem+json`); records
  the exchange and its span.
- **Collaborates with:** `OASRequest`, `OASCredential`, OTelKit.

### OASGenerator — service provider

- **Knows:** the class prefix and the output folder.
- **Decides:** the Objective-C name and type of each schema and operation.
- **Does:** writes a model class per schema and a client class with a
  method per `operationId`. A description it cannot generate in full is an
  error: nothing is written, and `oas-gen` exits 1.
- **Collaborates with:** `OASDocument`.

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
