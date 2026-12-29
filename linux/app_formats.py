"""Restricted, formatting-preserving color edits. No evaluator, imports or shell.
Parsers fail closed on ambiguous input. Parsed semantic checks ensure that the
targeted changes did not alter unrelated values; byte edits retain comments.
"""
import configparser
import copy
import io
import json
import re
from dataclasses import dataclass
from typing import Optional

HEX = re.compile(r"#?[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?\Z")
PLAIN = re.compile(r"[A-Za-z0-9_-]+\Z")
MAX_DEPTH = 48
MAX_NODES = 100000
MAX_FILE = 512 * 1024
TOKEN = re.compile(
    r'\s+|//[^\r\n]*|/\*[\s\S]*?\*/|"(?:[^"\\\x00-\x1f]|\\(?:["\\/bfnrt]|u[0-9a-fA-F]{4}))*"'
    r'|(?:-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?)|true|false|null|[{}\[\],:]'
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def decode(data):
    require(len(data) <= MAX_FILE, "Configuration exceeds the 512 KiB safe editing limit.")
    require(b"\x00" not in data, "Binary configuration is not supported.")
    # Retain a BOM as part of the source outside the parser.
    return data.decode("utf-8-sig"), data.startswith(b"\xef\xbb\xbf")


def encode(text, bom):
    data = text.encode("utf-8")
    if bom:
        data = b"\xef\xbb\xbf" + data
    require(len(data) <= MAX_FILE, "Resulting configuration exceeds the safe editing limit.")
    return data


@dataclass
class Node:
    start: int
    end: int
    value: object
    children: Optional[dict] = None
    close: int = -1
    last_end: int = -1
    trailing: bool = False
    key_start: int = -1
    comma: int = -1
    comma_end: int = -1


class Jsonc:
    """Parse JSON with line/block comments and trailing commas, with source spans."""
    def __init__(self, source):
        self.text = source
        self.tokens = []
        i = 0
        while i < len(source):
            match = TOKEN.match(source, i)
            require(match, "Invalid JSON/JSONC syntax (no changes made).")
            value = match.group()
            if not value.isspace() and not value.startswith(("//", "/*")):
                self.tokens.append((i, match.end(), value))
                require(len(self.tokens) <= MAX_NODES, "Configuration is too complex.")
            i = match.end()
        self.at = 0
        self.root = self.parse(0)
        require(self.at == len(self.tokens) and isinstance(self.root.value, dict),
                "Expected a single JSON/JSONC object.")

    def peek(self):
        return self.tokens[self.at][2] if self.at < len(self.tokens) else None

    def pop(self, expected=None):
        require(self.at < len(self.tokens), "Incomplete JSON/JSONC.")
        token = self.tokens[self.at]
        require(expected is None or token[2] == expected, "Invalid JSON/JSONC syntax.")
        self.at += 1
        return token

    def parse(self, depth):
        require(depth <= MAX_DEPTH, "Configuration nesting exceeds the safe editing limit.")
        start, end, value = self.pop()
        if value == "{":
            members = {}
            result = {}
            last = -1
            trailing = False
            while self.peek() != "}":
                key_start, _, name_token = self.pop()
                require(name_token.startswith('"'), "JSON object keys must be quoted.")
                name = json.loads(name_token)
                require(name not in members, "Duplicate JSON/JSONC key; cannot edit safely.")
                self.pop(":")
                child = self.parse(depth + 1)
                child.key_start = key_start
                members[name] = child
                result[name] = child.value
                last = child.end
                if self.peek() != ",":
                    trailing = False
                    break
                child.comma, child.comma_end, _ = self.pop(",")
                trailing = True
            close, end, _ = self.pop("}")
            return Node(start, end, result, members, close, last, trailing)
        if value == "[":
            result = []
            while self.peek() != "]":
                child = self.parse(depth + 1)
                result.append(child.value)
                if self.peek() != ",":
                    break
                self.pop(",")
            close, end, _ = self.pop("]")
            return Node(start, end, result)
        require(value not in ("}", "]", ",", ":"), "Invalid JSON/JSONC value.")
        parsed = json.loads(value)
        # JSON permits huge exponents; reject non-finite values in source.
        if isinstance(parsed, float):
            require(abs(parsed) != float("inf"), "Non-finite JSON number.")
        return Node(start, end, parsed)


def value_at(document, path):
    row = document
    for key in path:
        if not isinstance(row, dict) or key not in row:
            return None, False
        row = row[key]
    return row, True


def set_value(document, path, value):
    row = document
    for key in path[:-1]:
        if key not in row:
            row[key] = {}
        require(isinstance(row[key], dict), "Target color path is not an object.")
        row = row[key]
    row[path[-1]] = value


def nesting(path, value):
    for key in reversed(path):
        value = {key: value}
    return value


def display(value, present):
    if not present:
        return "(not set)"
    if isinstance(value, str) and (HEX.fullmatch(value) or re.fullmatch(r"0x[0-9a-fA-F]{6}", value)):
        return value
    return "(existing non-hex color value)"


def format_value(color, encoding, previous=None):
    if encoding == "preserve":
        require(isinstance(previous, str) and (HEX.fullmatch(previous) or
                re.fullmatch(r"0x[0-9a-fA-F]{6}", previous)),
                "A new adapter may only modify an existing hexadecimal color.")
        if previous.startswith("0x"):
            return "0x" + color[1:]
        if previous.startswith("#"):
            return color + (previous[7:] if len(previous) == 9 else "")
        return color[1:] + (previous[6:] if len(previous) == 8 else "")
    if encoding == "bare":
        return color[1:]
    if encoding == "rgb":
        return ",".join(str(int(color[i:i+2], 16)) for i in (1, 3, 5))
    require(encoding == "hex", "Unsupported color representation.")
    return color


def _json_insert(text, parent, key, value):
    close = parent.close
    require(close >= 0, "Target JSON object is missing.")
    eol = "\r\n" if "\r\n" in text else "\n"
    line_start = text.rfind("\n", 0, close) + 1
    closing_indent = text[line_start:close]
    is_block = not closing_indent.strip()
    encoded = json.dumps(key, ensure_ascii=False) + ": " + json.dumps(value, ensure_ascii=False, separators=(", ", ": "))
    if is_block:
        pos = line_start
        insertion = closing_indent + "  " + encoded + eol
    else:
        pos = close
        # Expand a newly edited inline object rather than growing an
        # unreadable 2,000-character settings line. Preserve all existing bytes.
        opening_line = text.rfind("\n", 0, parent.start) + 1
        leading = re.match(r"[ \t]*", text[opening_line:parent.start]).group()
        insertion = eol + leading + "  " + encoded + eol + leading
    result = text[:pos] + insertion + text[pos:]
    if parent.children and not parent.trailing:
        # The comma belongs immediately after the previous value, before comments.
        n = parent.last_end
        if n > pos:
            n += len(insertion)
        result = result[:n] + "," + result[n:]
    return result


def _json_edit(text, path, value, existing_only):
    root = Jsonc(text).root
    parent = root
    for i, key in enumerate(path):
        require(parent.children is not None, "JSON target is not an object.")
        if key not in parent.children:
            require(not existing_only, "Adapter fixture no longer contains a selected color field.")
            return _json_insert(text, parent, key, nesting(path[i+1:], value))
        node = parent.children[key]
        if i == len(path)-1:
            require(isinstance(node.value, str) or node.value is None, "Expected a scalar color field.")
            return text[:node.start] + json.dumps(value, ensure_ascii=False) + text[node.end:]
        parent = node
    raise ValueError("Empty color path.")


def toml_parser():
    try:
        import tomllib
        return tomllib
    except ImportError:
        try:
            import tomli
            return tomli
        except ImportError as exc:
            raise ValueError("TOML editing requires Python 3.11+ or the optional tomli package.") from exc


def parse_ini(text, foot=False):
    parser = configparser.ConfigParser(interpolation=None, strict=True, delimiters=("=",),
                                        empty_lines_in_values=False, allow_no_value=False,
                                        inline_comment_prefixes=("#",) if foot else None)
    parser.optionxform = str
    try:
        if foot:
            require(not re.search(r"(?m)^\s*\[ScenePackPreamble\]",text),"Reserved INI section.")
            # Foot permits main-section keys before the first header.
            parser.read_string("[ScenePackPreamble]\n"+text)
        else:
            parser.read_string(text)
    except configparser.Error as exc:
        # Do not include config content in errors (it can contain secrets).
        raise ValueError("INI file cannot be safely parsed.") from exc
    require(not parser.defaults(), "INI DEFAULT inheritance is not supported by the color editor.")
    result = {}
    for section in parser.sections():
        result[section] = {}
        for key, val in parser.items(section, raw=True):
            require("\n" not in val, "Multiline INI values cannot be safely edited.")
            result[section][key] = val
    return result


def parse_toml(text):
    parser = toml_parser()
    try:
        result = parser.loads(text)
    except Exception as exc:
        raise ValueError("TOML file cannot be safely parsed.") from exc
    require(isinstance(result, dict), "Expected a TOML table.")
    return result


def parse(kind, text):
    if kind == "jsonc":
        return Jsonc(text).root.value
    if kind == "toml":
        return parse_toml(text)
    if kind == "ini":
        return parse_ini(text)
    if kind == "foot-ini":
        return parse_ini(text,foot=True)
    raise ValueError("Unsupported declarative parser.")


def _section_edit(text, path, value, kind, existing_only, prior_exists):
    section = ".".join(path[:-1]) if kind == "toml" else path[0]
    key = path[-1]
    expected_path_len = len(path) >= 2 if kind == "toml" else len(path) == 2
    require(expected_path_len and all(PLAIN.fullmatch(p) for p in path),
            "Only plain section/key names are supported in this format.")
    eol = "\r\n" if "\r\n" in text else "\n"
    lines = text.splitlines(keepends=True)
    # This is a lexical convenience, not the source of truth. A full parser
    # verifies every semantic key after the edit (including multiline TOML).
    headers = []
    for i, line in enumerate(lines):
        match = re.fullmatch(r"[ \t]*\[([^\]\r\n]+)\][ \t]*(?:[#;].*)?", line.rstrip("\r\n"))
        if match and not match.group(1).startswith("["):
            headers.append((i, match.group(1).strip()))
    found = [i for i, name in headers if name == section]
    require(len(found) <= 1, "Ambiguous section; no changes made.")
    escaped = re.escape(key)
    # Inline TOML/INI comments stay exactly as written.
    if kind == "toml":
        pattern = re.compile(r'^([ \t]*'+escaped+r'[ \t]*=[ \t]*)("(?:(?:[^"\\\r\n])|\\.)*"|\'[^\'\r\n]*\')([ \t]*(?:#.*)?)(\r?\n)?$')
        rendered = json.dumps(value, ensure_ascii=False)
    elif kind == "foot-ini":
        pattern = re.compile(r'^([ \t]*'+escaped+r'[ \t]*=[ \t]*)([^#\r\n]*?)([ \t]*(?:#.*)?)(\r?\n)?$')
        rendered = value
    else:
        pattern = re.compile(r'^([ \t]*'+escaped+r'[ \t]*=[ \t]*)(.*?)([ \t]*)(\r?\n)?$')
        rendered = value
    if found:
        start = found[0] + 1
        stop = next((i for i, _ in headers if i >= start), len(lines))
        matches = [(i, pattern.fullmatch(lines[i])) for i in range(start, stop)]
        matches = [(i, match) for i, match in matches if match]
        require(len(matches) <= 1, "Ambiguous color key; no changes made.")
        if matches:
            i, match = matches[0]
            lines[i] = match.group(1) + rendered + match.group(3) + (match.group(4) or "")
            return "".join(lines)
        require(not existing_only and not prior_exists, "Color key requires a non-simple syntax; no changes made.")
        # Insert directly after header. Do not absorb comment/footer text.
        if lines[start-1] and not lines[start-1].endswith(("\n", "\r")):
            lines[start-1] += eol
        lines.insert(start, f"{key} = {rendered}{eol}")
        return "".join(lines)
    require(not existing_only and not prior_exists, "Color section requires a non-simple syntax; no changes made.")
    prefix = "" if not text or text.endswith("\n") else eol
    return text + prefix + eol + f"[{section}]{eol}{key} = {rendered}{eol}"


def structured(data, kind, bindings, colors, existing_only=False):
    text, bom = decode(data)
    before = parse(kind, text)
    expected = copy.deepcopy(before)
    changes = []
    for item in bindings:
        path = item["path"]
        prior, exists = value_at(expected, path)
        require(not existing_only or exists, "Adapter fixture no longer contains the selected color field.")
        require(not exists or isinstance(prior, str) or prior is None, "Color setting is not a scalar string.")
        result = format_value(colors[item["role"]], item.get("encoding", "hex"), prior)
        if exists and prior == result:
            continue
        if kind == "jsonc":
            text = _json_edit(text, path, result, existing_only)
        else:
            text = _section_edit(text, path, result, kind, existing_only, exists)
        set_value(expected, path, result)
        changes.append({"key": path, "before": display(prior, exists), "after": result})
    require(parse(kind, text) == expected, "Configuration semantics changed outside the selected color fields; refused.")
    return encode(text, bom), changes


def marker_bounds(text, adapter):
    start = f"# >>> ScenePack colors ({adapter}) >>>"
    end = f"# <<< ScenePack colors ({adapter}) <<<"
    lines = text.splitlines(keepends=True)
    markers = [(i, line.rstrip("\r\n")) for i, line in enumerate(lines) if
               line.lstrip().startswith(("# >>> ScenePack colors", "# <<< ScenePack colors"))]
    require(not markers or (len(markers) == 2 and markers[0][1] == start and
                            markers[1][1] == end and markers[0][0] < markers[1][0]),
            "Existing ScenePack marker is malformed or belongs to another adapter.")
    bounds = None if not markers else (markers[0][0], markers[1][0]+1)
    return lines, bounds, start, end


def managed(data, kind, adapter, bindings, colors):
    """Known Kitty/Ghostty block only. Existing unowned content is never replaced."""
    text, bom = decode(data)
    lines, bounds, start, end = marker_bounds(text, adapter)
    if kind == "ghostty":
        require(not re.search(r"(?m)^\s*config-file\s*=", text),
                "Ghostty config-file directives can override this profile. Choose the reviewed final config instead or export a theme.")
    eol = "\r\n" if "\r\n" in text else "\n"
    pair = {}
    rendered = []
    for item in bindings:
        key = item["path"][0]
        value = colors[item["role"]]
        if kind == "kitty":
            line = f"{key} {value}"
        elif key.startswith("palette:"):
            line = f"palette = {key.split(':')[1]}={value}"
        else:
            line = f"{key} = {value}"
        rendered.append(line)
        pair[key] = value
    if kind == "kitty":
        rule = re.compile(r"([A-Za-z0-9_]+) (#[0-9a-fA-F]{6})\Z")
    else:
        rule = re.compile(r"([A-Za-z0-9_-]+) = (#[0-9a-fA-F]{6})\Z")
    old = {}
    if bounds:
        a, b = bounds
        for line in lines[a+1:b-1]:
            plain = line.rstrip("\r\n")
            if kind == "ghostty" and plain.startswith("palette = "):
                m = re.fullmatch(r"palette = (\d{1,2})=(#[0-9a-fA-F]{6})", plain)
                require(m, "Managed Ghostty color block contains unrecognized text.")
                key, value = "palette:"+m.group(1), m.group(2)
            else:
                m = rule.fullmatch(plain)
                require(m, "Managed block contains unrecognized text; preserve it.")
                key, value = m.groups()
            require(key in pair and key not in old, "Managed block contains unmanaged or duplicate keys.")
            old[key] = value
        require(set(old) == set(pair), "Managed block has been edited outside its known color schema.")
    # Refuse continuations that can swallow the appended block. Ghostty config
    # has a flat key/value grammar; kitty permits includes and continuation.
    if not bounds:
        require(not text.rstrip().endswith("\\"), "Configuration ends in a continuation; cannot append safely.")
    block = eol.join([start, *rendered, end]) + eol
    if bounds:
        a, b = bounds
        updated = "".join(lines[:a])+block+"".join(lines[b:])
        # If a user moved the managed block before a conflicting assignment,
        # do not pretend it necessarily wins. Require the block to remain terminal.
        require(not "".join(lines[b:]).strip(), "Managed color block is not last; move it to the end after review.")
    else:
        updated = text + ("" if not text or text.endswith("\n") else eol) + block
    changes = [{"key": [key], "before": old.get(key, "(existing setting preserved above block)"),
                "after": value} for key, value in pair.items() if old.get(key) != value]
    return encode(updated, bom), changes


def color_candidates(data, kind, is_color_path):
    text, _ = decode(data)
    tree = parse(kind, text)
    found = []
    def visit(value, path):
        if len(path) > 8:
            return
        if isinstance(value, dict):
            for key, child in value.items():
                if isinstance(key, str):
                    visit(child, path+[key])
        elif (isinstance(value, str) and (HEX.fullmatch(value) or re.fullmatch(r"0x[0-9a-fA-F]{6}", value))
              and path and is_color_path(path)):
            found.append({"path": path, "color": value})
    visit(tree, [])
    require(len(found) <= 256, "Too many candidate fields; use a narrower configuration fixture.")
    return found


def _delete_value(tree,path):
    row=tree
    for key in path[:-1]:
        row=row[key]
    del row[path[-1]]


def _json_remove(text,path):
    node=Jsonc(text).root
    for key in path[:-1]:
        require(node.children is not None and key in node.children,"Color parent missing.")
        node=node.children[key]
    require(node.children is not None and path[-1] in node.children,"Color field missing.")
    child=node.children[path[-1]]
    # Do not discard a comment placed inside the owned key/value span by the user.
    raw=text[child.key_start:child.end]
    # Colors are simple string values; empty generated containers are also
    # safe. Refuse comments in the span instead of swallowing them.
    require(not re.search(r"//|/\*",raw),"Manual comment inside ScenePack field; preserve it.")
    left,right=child.key_start,child.end
    edits=[]
    if child.comma>=0:
        # Remove a separator with the owned member, keeping any between-token
        # comment (conservative refusal avoids swallowing a manual comment).
        require(not re.search(r"//|/\*",text[child.end:child.comma]),"Manual separator comment; preserve current file.")
        right=child.comma_end
    else:
        names=list(node.children)
        index=names.index(path[-1])
        if index>0:
            previous=node.children[names[index-1]]
            require(previous.comma>=0,"JSON separator missing.")
            edits.append((previous.comma,previous.comma_end))
    start_line=text.rfind("\n",0,left)+1
    end_line=text.find("\n",right)
    if end_line>=0 and not text[start_line:left].strip() and not text[right:end_line].strip():
        # Generated whole-line member: remove its indentation and newline.
        left,right=start_line,end_line+1
    else:
        # Inline member: remove only immediately adjacent horizontal space.
        while right<len(text) and text[right] in " \t":
            right+=1
    edits.append((left,right))
    for a,b in sorted(edits,reverse=True):
        text=text[:a]+text[b:]
    return text


def _section_remove(text,path,kind,section_only=False):
    section=".".join(path if section_only else path[:-1]) if kind=="toml" else path[0]
    key=path[-1]
    lines=text.splitlines(keepends=True)
    headers=[]
    for i,line in enumerate(lines):
        m=re.fullmatch(r"[ \t]*\[([^\]\r\n]+)\][ \t]*(?:[#;].*)?",line.rstrip("\r\n"))
        if m and not m.group(1).startswith("["):
            headers.append((i,m.group(1).strip()))
    matches=[i for i,s in headers if s==section]
    require(len(matches)==1,"Color section ambiguous; preserve current file.")
    first=matches[0]
    stop=next((i for i,_ in headers if i>first),len(lines))
    if section_only:
        # Only delete the header of an empty table; retain blank lines/comments.
        require(not re.search(r"[#;]",lines[first]),"Manual section comment; preserve current file.")
        del lines[first]
    else:
        pattern=re.compile(r"^[ \t]*"+re.escape(key)+r"[ \t]*=[ \t]*")
        candidates=[i for i in range(first+1,stop) if pattern.match(lines[i])]
        require(len(candidates)==1,"Color key ambiguous; preserve current file.")
        line=lines[candidates[0]].rstrip("\r\n")
        # Hex literals can contain #, so test for a comment after a quoted value
        # in TOML or after a whitespace delimiter in INI.
        if kind=="toml":
            require(re.fullmatch(r"[ \t]*"+re.escape(key)+r"[ \t]*=[ \t]*(?:\"[^\"\r\n]*\"|'[^'\r\n]*')[ \t]*",line),
                    "Manual comment or unusual TOML color syntax; preserve current file.")
        else:
            require(not re.search(r"\s[#;]",line.split("=",1)[1].strip()),"Manual INI color comment; preserve current file.")
        del lines[candidates[0]]
    return "".join(lines)


def restore_structured(current, original, applied, kind, bindings):
    """Revert only color values changed by the transaction; unrelated manual
    semantic and textual edits survive. Refuse modified color values or
    ambiguous/comment-bearing generated fields.
    """
    orig_text,_=decode(original)
    after_text,_=decode(applied)
    text,bom=decode(current)
    before=parse(kind,orig_text)
    after=parse(kind,after_text)
    expected=copy.deepcopy(parse(kind,text))
    restored=[]
    for item in bindings:
        path=item["path"]
        old,old_exists=value_at(before,path)
        new,new_exists=value_at(after,path)
        now,now_exists=value_at(expected,path)
        if (old_exists,old)==(new_exists,new):
            continue
        if (now_exists,now)==(old_exists,old):
            continue
        require((now_exists,now)==(new_exists,new),"A managed color was edited manually; preserve current file.")
        if old_exists:
            require(old is None or isinstance(old,str),"Stored original color is not a scalar.")
            if kind=="jsonc":
                text=_json_edit(text,path,old,True)
            else:
                text=_section_edit(text,path,old,kind,True,True)
            set_value(expected,path,old)
        else:
            if kind=="jsonc":
                text=_json_remove(text,path)
            else:
                text=_section_remove(text,path,kind)
            _delete_value(expected,path)
            # Drop only newly-created empty parent containers. Leave any
            # unrelated key added by the user inside such a parent intact.
            for depth in reversed(range(1,len(path))):
                parent=path[:depth]
                old_parent,old_parent_exists=value_at(before,parent)
                current_parent,parent_exists=value_at(expected,parent)
                if old_parent_exists or not parent_exists or current_parent!={}:
                    break
                if kind=="jsonc":
                    text=_json_remove(text,parent)
                elif kind in ("ini","foot-ini"):
                    text=_section_remove(text,parent,kind,section_only=True)
                else:
                    # TOML parent tables may be implicit. Delete an explicit
                    # header if present, otherwise parsing naturally drops it.
                    parsed=parse_toml(text)
                    current_table,table_exists=value_at(parsed,parent)
                    if table_exists and current_table=={}:
                        header=".".join(parent)
                        if re.search(r"(?m)^[ \t]*\["+re.escape(header)+r"\][ \t]*(?:[#;].*)?$",text):
                            text=_section_remove(text,parent,kind,section_only=True)
                        else:
                            # This parent may be implicit through another
                            # table header; final semantic verification decides.
                            pass
                _delete_value(expected,parent)
        restored.append(path)
    require(parse(kind,text)==expected,"Selective undo would change unrelated configuration semantics; refused.")
    return encode(text,bom),restored


def restore_managed(current, original, applied, adapter):
    text,bom=decode(current)
    old,_=decode(original)
    after,_=decode(applied)
    old_lines,old_bounds,_,_=marker_bounds(old,adapter)
    new_lines,new_bounds,_,_=marker_bounds(after,adapter)
    now_lines,now_bounds,_,_=marker_bounds(text,adapter)
    require(new_bounds is not None,"Stored applied color block is missing.")
    def block(lines,bounds):
        return "".join(lines[bounds[0]:bounds[1]]) if bounds else ""
    a,b,n=block(old_lines,old_bounds),block(new_lines,new_bounds),block(now_lines,now_bounds)
    if n==a:
        return current,[]
    require(n==b and now_bounds is not None,"ScenePack color block changed manually; preserve current file.")
    i,j=now_bounds
    result="".join(now_lines[:i])+a+"".join(now_lines[j:])
    return encode(result,bom),[["managed color block"]]
