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

**File > New > File from Template…** lists **Request…** under OpenAPI (the
extension's `openapi.newRequest` command, in VS Code's `file/newFile` menu).
Its options, as Xcode's, are the service and the operation: the service
starts as the open description's, or the one selected in the API
navigator. A window without services adds one there (**Add Service…**).
**Create** opens the request untitled, as New Request on an operation does;
**Previous** goes back to the template chooser, Request… selected.

A new request starts with each required parameter's example or a sample
of its schema, and a sample body. The line above the parameters shows the
request as it will be sent, or why it cannot be sent yet. For example, a
required value is missing, or the service has no credential for its
security scheme.

**Execute**, or **Editor > Run** (⌘↩), sends the request, with the
credentials its security asks for. **Show curl** opens the request as a curl
command in a new tab; **Copy curl** copies it. The file's text is JSON, so
the request can be kept in the project, and changed in its text tab too.

## Importing and exporting

**Import Requests…** (under **+**, or a right click) makes a service of
another tool's requests:

- a **Postman** collection (v2.0 or v2.1), with a Postman **environment**
  file when its variables are there;
- an **Insomnia** export (v4), with one of its environments;
- a **HAR** file, a browser's recording (the network tab's Save all as
  HAR): its fetch and XHR requests to the host chosen;
- a **curl** command, pasted (a browser's Copy as cURL makes one).

The import writes an OpenAPI 3.1 description and a request file for each
request to the folder named, and adds the service. The folder is a path in
the project; with no project open, it is beside the imported file (a
relative path there is from your home folder).

- Folders are tags. Each method and path is an operation, named after its
  request. A path's `:name` segments, and `{{name}}` segments whose value is
  an id, are path parameters. In a recording, numeric and UUID segments are
  path parameters too.
- The query, headers and cookies are parameters, their values examples.
  `Content-Type` gives the body's media type. `Accept` is left out.
  Bodies' and answers' schemas are made from their examples.
- Each way of signing in is a security scheme with a credential. A
  variable kept secret in a header, query or cookie value is an API key
  scheme. Secrets go to the credential store, never to a file. In a
  recording, a cookie whose name is a session's (sid, session, token, auth…)
  is an API key in a cookie.
- The server most requests go to is the description's. A request to another
  server gets that server on its operation.

What cannot be imported stops the import with the reason, and nothing is
written. That covers a variable no variable or environment gives, a
Postman `{{$dynamic}}` variable, an Insomnia template tag, a file sent as
the body or in a form, and a way of signing in that API Workbench has no
scheme for. Pre-request and test scripts are not imported.

A curl command can also be added to a service there is. Its request is
matched to the description's operations, and a `{name}` segment matches
any value. What does not match is added to the description, in its editor
as one undoable step if it is open. A header, query or cookie value named by
one of the service's API key schemes is that scheme's credential. The
request opens in a new builder.

**Export to Postman…** on a service saves it as a Postman v2.1 collection,
with a folder per tag and an item per request file of the service under
the description's folder. If there are none, it makes one item per
operation. The base URL is the `baseUrl` variable. Each security scheme is
written as Postman's way of signing in, with its secrets as empty variables
to fill in.

## Answers

The bottom area's API segment has two panes:

- **Results**: the last answer. Its status, time and size, with the request
  it answers, then its headers beside its body. A JSON body is indented.
- **Wire Log**: every exchange with the services, newest first: its time,
  method, status and URL. The one chosen is shown as it went: the request
  and the response, their headers and bodies. The values of credentials'
  headers and API keys are hidden. **Clear** empties the log.
