#!/usr/bin/env python3
"""Edge IT Vault fork: replaces the upstream product name in the app's UI strings.

    python3 Scripts/edge/rebrand_strings.py

Only string *values* change, in BitwardenResources/Localizations/*.lproj (Localizable.strings and
Localizable.stringsdict) and the app's AppShortcutsLocalizations and InfoPlist.strings. Keys stay as
they are, so the Swift code (generated Localizations) and future upstream merges keep working.
Mentions of Bitwarden's separate Authenticator app and Bitwarden's own domains/products that we do
not host are left alone. Safe to re-run after merging a new upstream release.
Same rules as the Android fork's scripts/edge/rebrand_strings.py.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BRAND = "Edge IT Vault"

PROTECT = [
    r"Bitwarden Authenticator",
    r"Bitwarden Secrets Manager",
    r"Bitwarden Inc\.?",
    r"Bitwarden, Inc\.?",
]

RULES = [
    (re.compile(r"\bBitwarden Password Manager\b"), BRAND),
    (re.compile(r"\bBitwarden (?:web )?vault\b", re.I), BRAND),
    (re.compile(r"\bBitwarden Send\b"), "Send"),
    (re.compile(r"\bBitwarden\b"), BRAND),
    (re.compile(r"\bBITWARDEN\b"), BRAND.upper()),
    (re.compile(r"Bitwarden[^\W\d_]+"), BRAND),
    (re.compile(r"(?<![\w.])bitwarden(?!\w)"), BRAND),
    (re.compile(r"Bitwarden"), BRAND),
]

PROTECT_RE = re.compile("|".join(PROTECT))
# "key" = "value";   (value may contain escaped quotes)
STRINGS_RE = re.compile(r'^(\s*"(?:[^"\\]|\\.)*"\s*=\s*")((?:[^"\\]|\\.)*)(";)', re.M)
# <string>value</string> in .stringsdict (keys are <key>, untouched)
DICT_RE = re.compile(r"(<string>)(.*?)(</string>)", re.S)


def rebrand_text(text: str) -> str:
    pieces = re.split(r"(https?://\S+|\S+@\S+|\b[\w.-]*bitwarden\.(?:com|eu|net|pw)\S*)", text)
    out = []
    for i, piece in enumerate(pieces):
        if i % 2:
            out.append(piece)
            continue
        protected = PROTECT_RE.split(piece)
        keep = PROTECT_RE.findall(piece)
        fixed = []
        for j, part in enumerate(protected):
            for rx, to in RULES:
                part = rx.sub(to, part)
            fixed.append(part)
            if j < len(keep):
                fixed.append(keep[j])
        out.append("".join(fixed))
    return "".join(out)


def files():
    for base in ("BitwardenResources/Localizations", "Bitwarden/Application/Support/AppShortcutsLocalizations"):
        yield from sorted((ROOT / base).glob("*.lproj/*.strings*"))
    yield from sorted((ROOT / "Bitwarden").glob("**/InfoPlist.strings"))


def main():
    n = changed = 0
    for path in files():
        n += 1
        try:
            src = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            src = path.read_text(encoding="utf-16")
        rx = DICT_RE if path.suffix == ".stringsdict" else STRINGS_RE
        out = rx.sub(lambda m: m.group(1) + rebrand_text(m.group(2)) + m.group(3), src)
        if out != src:
            path.write_text(out, encoding="utf-8")
            changed += 1
    print(f"strings files: {n}, changed: {changed}")


if __name__ == "__main__":
    main()
