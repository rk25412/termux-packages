#!/usr/bin/env python3
"""Print the packages needed at runtime by the given packages, one per line.

Usage: runtime-packages.py <dir with .deb files> <arch> <package>...

Building from source also leaves build-only dependencies (python, doxygen,
...) in the output directory. They must not end up in the bootstrap.
"""
import io
import pathlib
import re
import sys
import tarfile


def control_fields(deb):
    data = deb.read_bytes()
    if data[:8] != b"!<arch>\n":
        sys.exit(f"{deb.name}: not a deb file")
    pos = 8
    while pos + 60 <= len(data):
        name = data[pos:pos + 16].decode().strip().rstrip("/")
        size = int(data[pos + 48:pos + 58])
        body = data[pos + 60:pos + 60 + size]
        pos += 60 + size + size % 2
        if name.startswith("control.tar"):
            with tarfile.open(fileobj=io.BytesIO(body)) as tar:
                for member in tar:
                    if member.name.lstrip("./") == "control":
                        text = tar.extractfile(member).read().decode()
                        return dict(re.findall(r"^([\w-]+): *(.*)$", text, re.M))
    sys.exit(f"{deb.name}: no control file")


def names(value):
    """Yield the list of alternatives for each entry of a dependency field."""
    for entry in value.split(","):
        found = [re.split(r"[\s(:]", a.strip())[0] for a in entry.split("|")]
        found = [n for n in found if n]
        if found:
            yield found


def main():
    debs_dir, arch, roots = sys.argv[1], sys.argv[2], sys.argv[3:]
    packages, providers = {}, {}
    for deb in sorted(pathlib.Path(debs_dir).glob("*.deb")):
        fields = control_fields(deb)
        if fields["Architecture"] not in (arch, "all"):
            continue
        packages[fields["Package"]] = fields
        for (name, *_) in names(fields.get("Provides", "")):
            providers.setdefault(name, fields["Package"])

    needed, missing = set(), []
    queue = [([root], "requested") for root in roots]
    while queue:
        options, wanted_by = queue.pop()
        resolved = [n if n in packages else providers.get(n) for n in options]
        resolved = [n for n in resolved if n]
        if not resolved:
            missing.append(f"{' | '.join(options)} ({wanted_by})")
            continue
        if needed.intersection(resolved):
            continue
        package = resolved[0]
        needed.add(package)
        for field in ("Pre-Depends", "Depends"):
            for dep in names(packages[package].get(field, "")):
                queue.append((dep, f"needed by {package}"))

    if missing:
        sys.exit("No .deb file for: " + ", ".join(sorted(set(missing))))
    print("\n".join(sorted(needed)))


main()
