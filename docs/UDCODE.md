# API Workbench in UDCode

OASKit ships a [UDCode](https://github.com/ashalkhakov/UDCodeKit) extension,
API Workbench. It edits OpenAPI descriptions and calls the services they
describe, inside UDCode:

- edit a description as its model, in an outline and an inspector;
- keep the services you work with, and named credentials for them;
- build requests as files in your project, and send them from the editor,
  or copy them as curl;
- read the answers and the wire log in the bottom area.

## Installing it

Each OASKit release attaches a package for each platform:

| UDCode on | Package |
|---|---|
| macOS, Apple silicon | `openapi-<version>-darwin-arm64.udcx` |
| macOS, Intel | `openapi-<version>-darwin-x64.udcx` |
| Linux (the AppImage), x86_64 | `openapi-<version>-linux-x64.udcx` |
| Linux, aarch64 | `openapi-<version>-linux-arm64.udcx` |
| Windows | `openapi-<version>-win32-x64.udcx` |

Install it with **UDCode > Extensions… > Install from Package…**, or from a
shell with `UDCode --install-extension openapi-<version>-<platform>.udcx`,
then start UDCode again. A package states the UDCode versions it is for
(`engines.udcode` in its `package.json`: 0.22.6 and later 0.22 releases).
UDCode refuses a package built for another version or another platform.

## Descriptions

A `.yaml`, `.yml` or `.json` file whose top level has `openapi` opens as a
description: OpenAPI 3.0 or 3.1, in JSON or YAML. Any other such file opens
as text. A Swagger 2.0 file (top level `swagger`) is refused, with the
reason.

The description's tab shows its outline. Each element is under its owner,
with its name, its kind and a line about it: a summary, a title, a type, or
the `$ref` it points to. The element chosen is shown in the **Element**
inspector, which lists the fields that hold values:

- text and numbers, typed in place;
- switches, as checkboxes;
- examples, defaults and enumerations, as JSON.

A field that holds objects (an operation's responses, a schema's properties)
is in the outline instead. A right click on an element offers:

- **Add**: what the element can hold. A path to the description, an
  operation to a path, a property to a schema, a parameter to an operation.
  A new entry of a map (a path, a property, a schema) is named `new`, and
  its name is ready to be typed.
- **Rename**: a map's entry renamed in place (double-click does the same).
  When a schema or another component is renamed, the `$ref`s to it follow.
- **Remove**: the element taken out of its owner.
- **New Request**: a request to the operation chosen (see Requests).
- **Show as Text**: the description's text, in a text tab.

Every change is made to the model and is one step of **Edit > Undo**. The
text is written only when the description is saved, or while a text tab
shows it. When it is written, the description's comments, quoting, key
order and indentation stay as they were, except where something changed.
Text typed in the text tab is read back as the model, as one step; text
that does not read is refused. The problems the validator finds are in the
Issues navigator. Choosing one selects its element.

## Services and credentials

The **APIs** navigator lists the window's services and your credentials:

- **The project's services** are kept in its `.udcode/settings.json`
  (`"openapiServices"`), so everyone who opens the folder has them. Each
  one has a name, the description's path in the project, a base URL (left
  empty, the description's first server), and the name of the credential
  for each of the description's security schemes.
- **Your services**, for every project, are kept in UDCode's defaults.
- **Credentials** are yours, named, and used by any service in any
  project, as n8n's are. The types are:
  - an API key;
  - HTTP Basic or Digest;
  - a bearer token, or headers of your own;
  - OAuth 1.0a;
  - OAuth 2: client credentials, password, authorization code with PKCE,
    the device flow, refreshed when they expire;
  - OpenID Connect;
  - a client certificate;
  - AWS Signature Version 4;
  - a signed JWT.

  A credential's sheet asks for what its type needs, a field each, ✱
  before those it cannot do without; a field's hint shows in it while it
  is empty, and in its tooltip. What is missing or wrong shows in red
  under its field when you add the credential. An API key's **Sent as**
  and **Sent in** are for a service whose description names no API key
  scheme; a description that has one says where the key goes.

  A credential's settings are kept in UDCode's defaults. Its secrets are
  kept where UDCode keeps passwords: the Keychain on macOS, the Secret
  Service on Linux, Windows Credential Manager. Nothing secret is written
  to a project or to a description.

Add a service or a credential with **+**. A right click on one edits it,
removes it, or signs its credentials in. An OAuth 2 sign-in opens the
browser, or shows the device flow's code. Under each service are its
operations, by tag. Double-click an operation to start a request to it,
and a service to open its description.

## Requests

A request is an `.oasreq` file, built in the request builder:

- the service and the operation;
- a value for each parameter. Values are typed as text and read as their
  schemas' types: a number, `true`, a comma-separated array, a JSON object.
  A required parameter is marked `*`;
- the body's media type and its text: JSON for JSON media types, and for
  form and multipart bodies a JSON object of the fields.

A new request starts with each required parameter's example or a sample
of its schema, and a sample body. The line above the parameters shows the
request as it will be sent, or why it cannot be sent yet. For example, a
required value is missing, or the service has no credential for its
security scheme.

**Execute**, or **Editor > Run** (⌘↩), sends the request, with the
credentials its security asks for. **Show curl** opens the request as a curl
command in a new tab; **Copy curl** copies it. The file's text is JSON, so
the request can be kept in the project, and changed in its text tab too.

## Answers

The bottom area's API segment has two panes:

- **Results**: the last answer. Its status, time and size, with the request
  it answers, then its headers beside its body. A JSON body is indented.
- **Wire Log**: every exchange with the services, newest first: its time,
  method, status and URL. The one chosen is shown as it went: the request
  and the response, their headers and bodies. The values of credentials'
  headers and API keys are hidden. **Clear** empties the log.
