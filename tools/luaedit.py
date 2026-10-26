# Small helpers for editing Luau source safely from Python (used when reorganising the scripts): find the code
# parts of a file, leaving strings and comments alone, and rename identifiers in code only.
import re

IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


def code_spans(src):
    """(start, end) of each stretch of code: everything that isn't a string or a comment."""
    spans, i, start, n = [], 0, 0, len(src)
    while i < n:
        c = src[i]
        if c == "-" and src.startswith("--", i):
            spans.append((start, i))
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                j = src.find(close, i + len(m.group(0)))
                i = n if j < 0 else j + len(close)
            else:
                j = src.find("\n", i)
                i = n if j < 0 else j
            start = i
        elif c in "\"'":
            spans.append((start, i))
            j = i + 1
            while j < n and src[j] != c:
                j += 2 if src[j] == "\\" else 1
            i = j + 1
            start = i
        elif c == "[" and re.match(r"\[(=*)\[", src[i:]):
            m = re.match(r"\[(=*)\[", src[i:])
            spans.append((start, i))
            close = "]" + m.group(1) + "]"
            j = src.find(close, i + len(m.group(0)))
            i = n if j < 0 else j + len(close)
            start = i
        else:
            i += 1
    spans.append((start, n))
    return [s for s in spans if s[0] < s[1]]


def identifiers(src):
    """Each identifier in code: (start, end, name, is_field), where is_field means it follows . or : (a field or
    method name, not a variable) or is a table constructor's key ({ name = ... })."""
    out = []
    depth = []  # open brackets, innermost last
    for a, b in code_spans(src):
        i = a
        while i < b:
            c = src[i]
            if c in "({[":
                depth.append(c)
                i += 1
                continue
            if c in ")}]":
                if depth:
                    depth.pop()
                i += 1
                continue
            m = IDENT.match(src, i)
            if m and (i == 0 or not (src[i - 1].isalnum() or src[i - 1] == "_")):
                name = m.group(0)
                j = i - 1
                while j >= 0 and src[j] in " \t":
                    j -= 1
                field = j >= 0 and ((src[j] == "." and not (j > 0 and src[j - 1] == ".")) or src[j] == ":")
                if not field and depth and depth[-1] == "{":
                    k = m.end()
                    while k < len(src) and src[k] in " \t":
                        k += 1
                    if src.startswith("=", k) and not src.startswith("==", k):
                        p = j
                        if p >= 0 and src[p] in "{,;":
                            field = True
                        elif p >= 0 and src[p] == "\n":
                            # (a key at the start of a line: look back past the newline for { or ,)
                            q = p
                            while q >= 0 and src[q] in " \t\r\n":
                                q -= 1
                            field = q >= 0 and src[q] in "{,;"
                out.append((i, m.end(), name, field))
                i = m.end()
                continue
            i += 1
    return out


def rename(src, mapping):
    """Renames variables (not fields or keys) in code: mapping is old name -> new text."""
    parts, last = [], 0
    for s, e, name, field in identifiers(src):
        if not field and name in mapping:
            parts.append(src[last:s])
            parts.append(mapping[name])
            last = e
    parts.append(src[last:])
    return "".join(parts)
