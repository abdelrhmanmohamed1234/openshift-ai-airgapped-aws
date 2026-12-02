#!/usr/bin/env python3
"""Convert AWS CredentialsRequests into IAM policy files for Terraform.

Usage: credreqs-to-policies.py <credreqs_dir> <output_dir>

Writes:
  <output_dir>/<credreq-name>.json   one IAM policy document per request
  <output_dir>/secrets.json          {credreq-name: {name, namespace}} index
"""
import glob
import json
import os
import sys

import yaml


def main(src: str, dst: str) -> None:
    os.makedirs(dst, exist_ok=True)
    index = {}

    for path in sorted(glob.glob(os.path.join(src, "*.yaml"))):
        with open(path) as fh:
            for doc in yaml.safe_load_all(fh):
                if not doc or doc.get("kind") != "CredentialsRequest":
                    continue
                spec = doc.get("spec", {})
                provider = spec.get("providerSpec", {})
                if provider.get("kind") != "AWSProviderSpec":
                    continue

                name = doc["metadata"]["name"]
                statements = []
                for entry in provider.get("statementEntries", []):
                    stmt = {
                        "Effect": entry["effect"],
                        "Action": entry["action"],
                        "Resource": entry.get("resource", "*"),
                    }
                    if entry.get("policyCondition"):
                        stmt["Condition"] = entry["policyCondition"]
                    statements.append(stmt)

                with open(os.path.join(dst, f"{name}.json"), "w") as out:
                    json.dump({"Version": "2012-10-17", "Statement": statements}, out, indent=2)

                index[name] = {
                    "name": spec["secretRef"]["name"],
                    "namespace": spec["secretRef"]["namespace"],
                }

    with open(os.path.join(dst, "secrets.json"), "w") as out:
        json.dump(index, out, indent=2, sort_keys=True)

    print(f"{len(index)} credentials requests converted")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
