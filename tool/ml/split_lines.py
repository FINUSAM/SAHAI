"""Shared by both models: line breaks and bullets are always cuts (the app's
rules handle them exactly), so a model only ever sees one line at a time."""

import re

BULLET = re.compile(r"^\s*(?:[-*•]+|\d+[.)])\s*")


def lines_of(text):
    out = []
    for raw in text.split("\n"):
        line = BULLET.sub("", raw).strip()
        if line:
            out.append(line)
    return out


def per_line_examples(row):
    """Cuts a generated {text, labels} row (labels per whitespace word, with
    'NL' at line breaks) into one (words, labels) pair per line."""
    words = row["text"].split()
    labels = [l for l in row["labels"] if l != "NL"]
    assert len(words) == len(labels), row
    # Rebuild lines from the text so word positions line up.
    out, i = [], 0
    for raw in row["text"].split("\n"):
        n = len(raw.split())
        w, l = raw.split(), labels[i : i + n]
        i += n
        # A bullet word is always O; drop it so lines look like the app's.
        while w and BULLET.fullmatch(w[0] + " "):
            w, l = w[1:], l[1:]
        if not w:
            continue
        l = list(l)
        first = next((k for k, x in enumerate(l) if x != "O"), None)
        if first is not None and l[first] == "I":
            l[first] = "B"
        out.append((w, l))
    return out


def items_from(words, labels):
    items, cur = [], None
    for w, l in zip(words, labels):
        if l == "B" or (l == "I" and cur is None):
            if cur:
                items.append(cur)
            cur = [w]
        elif l == "I":
            cur.append(w)
        else:
            if cur:
                items.append(cur)
            cur = None
    if cur:
        items.append(cur)
    return [" ".join(i).rstrip(".,;:!") for i in items]
