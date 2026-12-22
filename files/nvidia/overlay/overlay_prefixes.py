#!/usr/bin/env python3
"""Check the NVIDIA overlay layer against its base and list its allowed prefixes.

oci/keel-nvidia.bst appends one overlay layer to oci/keel-base.bst. Dakota's
`ownership_metadata.py finalize-overlay` only accepts paths that the caller
names with --allow-prefix. Dakota's own boot layer has a short fixed list. This
layer carries about a hundred driver files whose names change with the driver
version, so the list is computed here, after checking that the overlay replaces
nothing in the base except the paths named with --replace. That check is what
the fixed list gives Dakota: no base file changes by accident.

Prints one absolute path per line: every file and symlink of the overlay, every
empty directory, and each --tree once instead of its contents.

Usage:
  overlay_prefixes.py --overlay DIR --base-sidecar FILE
                      [--replace /path]... [--tree /path]...
"""

import argparse
import json
import os
import sys


def overlay_paths(root, rel=""):
    """Yield (relative path, kind) for everything below root/rel.

    kind is f (file), l (symlink, also to a directory), d (directory with
    content) or e (empty directory).
    """
    with os.scandir(os.path.join(root, rel)) as entries:
        children = sorted(entries, key=lambda entry: entry.name)
    for entry in children:
        path = os.path.join(rel, entry.name)
        if entry.is_symlink():
            yield path, "l"
        elif entry.is_dir(follow_symlinks=False):
            sub = list(overlay_paths(root, path))
            yield path, "d" if sub else "e"
            yield from sub
        else:
            yield path, "f"


def base_paths(sidecar):
    with open(sidecar, encoding="utf-8") as handle:
        document = json.load(handle)
    return {entry["path"].lstrip("/") for entry in document["entries"]}


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--overlay", required=True)
    parser.add_argument("--base-sidecar", required=True)
    parser.add_argument("--replace", action="append", default=[],
                        help="base path the overlay may replace")
    parser.add_argument("--tree", action="append", default=[],
                        help="directory whose whole content is allowed")
    args = parser.parse_args()

    base = base_paths(args.base_sidecar)
    replace = {path.lstrip("/") for path in args.replace}
    trees = [path.strip("/") for path in args.tree]

    allowed = []
    clashes = []
    for rel, kind in sorted(overlay_paths(args.overlay)):
        if kind == "d":
            continue
        if any(rel == tree or rel.startswith(tree + "/") for tree in trees):
            continue
        if kind in ("f", "l") and rel in base and rel not in replace:
            clashes.append(rel)
        allowed.append(rel)
    # A tree is allowed as a whole, but must not clash with the base either.
    for rel, kind in overlay_paths(args.overlay):
        if kind in ("f", "l") and rel in base and rel not in replace:
            if any(rel == tree or rel.startswith(tree + "/") for tree in trees):
                clashes.append(rel)

    if clashes:
        print("overlay_prefixes: the overlay replaces base paths that nothing allows:",
              file=sys.stderr)
        for rel in sorted(set(clashes))[:30]:
            print("  /" + rel, file=sys.stderr)
        return 1
    for tree in trees:
        if not os.path.isdir(os.path.join(args.overlay, tree)):
            print("overlay_prefixes: tree /%s is not in the overlay" % tree, file=sys.stderr)
            return 1
        print("/" + tree)
    for rel in allowed:
        print("/" + rel)
    return 0


if __name__ == "__main__":
    sys.exit(main())
