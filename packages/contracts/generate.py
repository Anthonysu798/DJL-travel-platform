"""Generate TypeScript and Dart model/transport bindings from openapi.json.

Usage: python3 generate.py [--check]. With --check nothing is written and any drift exits non-zero.

Named string enums (component schemas with "enum") become a TypeScript union type plus a values list,
and a Dart enum with the wire value and tryParse. Dart model fields keep the wire string so a value
added in a later minor version never fails parsing; each enum-typed field also gets a typed getter
(<field>Value) that returns null for an unknown value.
"""
from pathlib import Path
import sys, json, re

root = Path(__file__).parent
spec = json.loads((root/"openapi.json").read_text())
schemas = spec["components"]["schemas"]
version = spec["info"]["version"]

def ref_name(s): return s["$ref"].split("/")[-1]
def is_enum_schema(name): return "enum" in schemas[name] and schemas[name].get("type") == "string"
def enum_ref(s): return "$ref" in s and is_enum_schema(ref_name(s))
def class_name(key): return "ApiErrorBody" if key == "Error" else key
def one_line(text): return re.sub(r"\s+", " ", text).strip()

def typ(s, lang):
    if "$ref" in s:
        name = ref_name(s)
        if is_enum_schema(name): return name if lang == "ts" else "String"
        return class_name(name)
    if lang == "ts" and "enum" in s: return " | ".join(json.dumps(x) for x in s["enum"])
    t = s.get("type")
    if isinstance(t, list):
        base = [x for x in t if x != "null"][0]
        return typ({**s, "type": base}, lang) + (" | null" if lang == "ts" else "?")
    if t == "array": return ("Array<" if lang == "ts" else "List<") + typ(s["items"], lang) + ">"
    return {"string": ("string", "String"), "integer": ("number", "int"), "number": ("number", "double"), "boolean": ("boolean", "bool"),
            "object": ("Record<string, unknown>", "Map<String, dynamic>")}[t][lang == "dart"]

def dartread(s, expr):
    if "$ref" in s and not enum_ref(s): return typ(s, "dart") + ".fromJson(" + expr + " as Map<String, dynamic>)"
    if s.get("type") == "array":
        return "(" + expr + " as List).map((entry) => " + dartread(s["items"], "entry") + ").toList()"
    if s.get("type") == "number": return "(" + expr + " as num).toDouble()"
    return expr + " as " + typ(s, "dart")

# Dart identifiers for enum members: lowerCamelCase of the wire value unless x-enum-varnames names them.
dart_reserved = {"assert", "break", "case", "catch", "class", "const", "continue", "default", "do", "else", "enum", "extends", "false",
                 "final", "finally", "for", "if", "in", "is", "new", "null", "rethrow", "return", "super", "switch", "this", "throw",
                 "true", "try", "var", "void", "while", "with", "values", "index", "name", "hashCode", "runtimeType", "toString",
                 "noSuchMethod", "value", "tryParse"}
def member_names(name, s):
    bad = [v for v in s["enum"] if not isinstance(v, str) or not re.fullmatch(r"[A-Za-z0-9_.-]+", v)]
    if bad: sys.exit(f"Enum {name}: values {bad} need escaping before they can be generated")
    names = s.get("x-enum-varnames") or [re.sub(r"_([a-z0-9])", lambda m: m.group(1).upper(), v) for v in s["enum"]]
    if len(names) != len(s["enum"]) or len(set(names)) != len(names):
        sys.exit(f"Enum {name}: x-enum-varnames must name each value once")
    for member in names:
        if not re.fullmatch(r"[a-z][A-Za-z0-9]*", member) or member in dart_reserved:
            sys.exit(f"Enum {name}: '{member}' is not a usable Dart member name; set x-enum-varnames")
    return names

def ts_doc(text, indent=""):
    return [indent + "/** " + one_line(text).replace("*/", "*\\/") + " */"]
def dart_doc(text, indent=""):
    return [indent + "/// " + one_line(text)]

ts = ["// Generated from openapi.json by generate.py. Do not edit.\n", f"export const contractVersion = {json.dumps(version)};\n"]
dart = ["// Generated from openapi.json by generate.py. Do not edit.\n", f"const contractVersion = '{version}';\n"]

for key, s in schemas.items():
    if not is_enum_schema(key): continue
    if s.get("description"): ts += ts_doc(s["description"]); dart += dart_doc(s["description"])
    values = s["enum"]
    ts.append(f"export type {key} = " + " | ".join(json.dumps(v) for v in values) + ";")
    ts.append(f"export const {key[0].lower() + key[1:]}Values: readonly {key}[] = [" + ", ".join(json.dumps(v) for v in values) + "];\n")
    members = member_names(key, s)
    dart.append(f"enum {key} {{")
    dart += [f"  {m}('{v}'){',' if i < len(values) - 1 else ';'}" for i, (m, v) in enumerate(zip(members, values))]
    dart += ["", f"  const {key}(this.value);", "", "  /// The wire value.", "  final String value;", "",
             "  /// The member for [value], or null for a value this client does not know.",
             f"  static {key}? tryParse(Object? value) {{", "    for (final member in values) {",
             "      if (member.value == value) return member;", "    }", "    return null;", "  }", "}\n"]

for key, s in schemas.items():
    if is_enum_schema(key): continue
    name = class_name(key)
    props = s["properties"]; req = s["required"]
    if s.get("description"): ts += ts_doc(s["description"]); dart += dart_doc(s["description"])
    ts.append("export interface " + name + " {")
    dart.append("class " + name + " {")
    for f, v in props.items():
        if v.get("description"): ts += ts_doc(v["description"], "  ")
        ts.append(f"  {f}{'' if f in req else '?'}: {typ(v, 'ts')};")
        dt = typ(v, "dart")
        if v.get("description"): dart += dart_doc(v["description"], "  ")
        dart.append(f"  final {dt}{'?' if f not in req and not dt.endswith('?') else ''} {f};")
    ts.append("}\n")
    if props:
        dart.append("  const " + name + "({" + ", ".join(("required " if f in req else "") + "this." + f for f in props) + "});")
        dart.append("  factory " + name + ".fromJson(Map<String, dynamic> json) => " + name + "(")
        for f, v in props.items():
            expr = "json['" + f + "']"
            value = dartread(v, expr)
            if f not in req and not typ(v, "dart").endswith("?"): value = expr + " == null ? null : " + value
            dart.append("    " + f + ": " + value + ",")
        dart.append("  );")
    else: dart.extend(["  const " + name + "();", "  factory " + name + ".fromJson(Map<String, dynamic> json) => const " + name + "();"])
    for f, v in props.items():
        if enum_ref(v):
            enum_name = ref_name(v)
            dart.append(f"  /// [{f}] as a [{enum_name}], or null when this client does not know the value.")
            dart.append(f"  {enum_name}? get {f}Value => {enum_name}.tryParse({f});")
    dart.append("  Map<String, dynamic> toJson() => {")
    for f, v in props.items():
        nested = "$ref" in v and not enum_ref(v)
        suffix = ("?.toJson()" if f not in req else ".toJson()") if nested else ("?" if f not in req else "") + ".map((e) => e.toJson()).toList()" if v.get("type") == "array" and "$ref" in v["items"] and not enum_ref(v["items"]) else ""
        dart.append("    " + ("if (" + f + " != null) " if f not in req else "") + "'" + f + "': " + f + suffix + ",")
    dart.append("  };\n}\n")

ts += ["export type Transport = (method: string, path: string, body?: unknown, headers?: Record<string,string>) => Promise<unknown>;",
       "export class DjlClient {", "  constructor(private readonly transport: Transport) {}"]
dart += ["typedef Transport = Future<Map<String, dynamic>> Function(String method, String path, Map<String, dynamic>? body, Map<String, String> headers);",
         "class DjlClient {", "  final Transport transport;", "  const DjlClient(this.transport);"]
for path, methods in spec["paths"].items():
  for verb, op in methods.items():
    name = op["operationId"]; out = typ(op["responses"]["2XX"]["content"]["application/json"]["schema"], "dart")
    body = op.get("requestBody", {}).get("content", {}).get("application/json", {}).get("schema")
    parameters = [p for p in op.get("parameters", []) if "$ref" not in p]
    targs = []; dargs = []; dp = "'" + path + "'"; tp = "`" + path + "`"
    for part in re.findall(r"{([a-zA-Z]+)}",path):
        targs += [part+": string"]; dargs += ["String "+part]
        tp = tp.replace("{"+part+"}", "${encodeURIComponent("+part+")}")
        dp = dp.replace("{"+part+"}", "${Uri.encodeComponent("+part+")}")
    if body:
        targs += ["body: " + typ(body, "ts")]; dargs += [typ(body, "dart") + " body"]
    header = any(p["in"] == "header" and p["name"] == "Idempotency-Key" for p in parameters)
    if header: targs += ["idempotencyKey: string"]; dargs += ["String idempotencyKey"]
    query = [p for p in parameters if p["in"] == "query"]
    required = [p["name"] for p in query if p.get("required")]
    if query:
        targs += ["query: Record<string,string>" + ("" if required else " = {}")]
        dargs += ["Map<String,String> query" if required else "[Map<String,String> query = const {}]"]
        tp += " + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')"
        dp = "Uri.parse(" + dp + ").replace(queryParameters: query.isEmpty ? null : query).toString()"
    if required:
        note = "Query must include " + ", ".join(required) + "."
        ts += ts_doc(note, "  "); dart += dart_doc(note, "  ")
    ts.append("  " + name + "(" + ", ".join(targs) + "): Promise<" + out + "> { return this.transport('" + verb.upper() + "', " + tp + (", body" if body else "") + (", {'Idempotency-Key': idempotencyKey}" if header else "") + ") as Promise<" + out + ">; }")
    dart.append("  Future<" + out + "> " + name + "(" + ", ".join(dargs) + ") async => " + out + ".fromJson(await transport('" + verb.upper() + "', " + dp + ", " + ("body.toJson()" if body else "null") + ", " + ("{'Idempotency-Key': idempotencyKey}" if header else "const {}") + "));")
ts += ["}"]; dart += ["}"]
files = {"generated/client.ts": "\n".join(ts) + "\n", "generated/dart/lib/djl_contracts.dart": "\n".join(dart) + "\n",
         "generated/dart/pubspec.yaml": f"name: djl_contracts\ndescription: Generated v{version} synthetic travel API bindings.\nversion: {version}\npublish_to: none\nenvironment:\n  sdk: '>=3.3.0 <4.0.0'\n"}
for path, content in files.items():
    target = root/path
    if "--check" in sys.argv:
        if not target.exists() or target.read_text() != content: sys.exit("Contract drift in " + path)
    else:
        target.parent.mkdir(parents=True, exist_ok=True); target.write_text(content)
