#!/usr/bin/env python3
"""Apply the UPI edits to the generated manifests.

Usage: edit-manifests.py <install_dir>

  - masters are not schedulable for workloads
  - no Route53 zones managed by the cluster (DNS is in Terraform)
"""
import os
import sys

import yaml


def edit(path: str, fn) -> None:
    with open(path) as fh:
        doc = yaml.safe_load(fh)
    fn(doc)
    with open(path, "w") as fh:
        yaml.safe_dump(doc, fh, default_flow_style=False)


def main(install_dir: str) -> None:
    manifests = os.path.join(install_dir, "manifests")

    edit(
        os.path.join(manifests, "cluster-scheduler-02-config.yml"),
        lambda d: d["spec"].__setitem__("mastersSchedulable", False),
    )

    def drop_zones(d):
        d["spec"].pop("privateZone", None)
        d["spec"].pop("publicZone", None)

    edit(os.path.join(manifests, "cluster-dns-02-config.yml"), drop_zones)
    print("manifests edited")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
