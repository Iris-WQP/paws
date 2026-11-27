"""Replay the trace-based spill-count search on the archived factorial(30) call tree."""
import argparse
import json
from pathlib import Path


def find_limits(node, limits):
    for child in node["children"]:
        site = child["site"]
        available = child["entry_depth"] - node["entry_depth"]
        limits[site] = min(limits.get(site, available), available)
        find_limits(child, limits)


def peak(node, spills, inherited=0):
    removed = inherited + spills.get(node["site"], 0)
    result = node["local_peak"] - removed
    for child in node["children"]:
        result = max(result, peak(child, spills, removed))
    return result


def select(tree, target):
    limits = {}
    find_limits(tree, limits)
    spills = {}
    depth = peak(tree, spills)
    for site, limit in limits.items():
        for count in range(1, limit + 1):
            if depth <= target:
                return depth, spills
            spills[site] = count
            depth = peak(tree, spills)
    return depth, spills


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("targets", type=int, nargs="*", default=[128, 64, 32])
    args = parser.parse_args()
    tree = json.loads(Path(__file__).with_name("factor30-call-tree.json").read_text())
    print(f"Original modeled peak: {peak(tree, {})} entries")
    for target in args.targets:
        depth, counts = select(tree, target)
        print(f"Target {target}: modeled peak {depth}, spills by call site {counts}")
