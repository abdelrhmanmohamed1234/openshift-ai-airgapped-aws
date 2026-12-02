# Air-gapped OpenShift 4.21 on AWS (UPI) with OpenShift AI

One command builds a fully disconnected OpenShift cluster on AWS the way
on-prem banks run it: a bastion with a Quay mirror registry, HAProxy as the
load balancer, httpd serving ignition, and cluster nodes in a subnet with **no
route to the internet**. It then applies post-installation best practices
(security, operations, CIS) and installs Red Hat OpenShift AI.

```
./deploy.sh      # ~4-6 hours, resumable
./destroy.sh     # removes everything, including CSI-created volumes
```

## Architecture

```mermaid
flowchart LR
  laptop[Laptop<br/>Terraform + Ansible] -- SSH --> bastion
  subgraph VPC 10.0.0.0/16
    subgraph Public subnet 10.0.0.0/24
      bastion[Bastion 10.0.0.100<br/>Quay :8443<br/>httpd :8080<br/>HAProxy<br/>VIP .254 API/MCS<br/>VIP .253 Ingress]
    end
    subgraph Private subnet 10.0.1.0/24 - no internet route
      m[3 masters<br/>10.0.1.11-13]
      w[2 workers<br/>10.0.1.14-15]
      b[bootstrap<br/>10.0.1.10, temporary]
    end
    ep[EC2 VPC endpoint]
  end
  bastion -- images, ignition, API --> m & w & b
  m & w --> ep
```

| Component | Where | Purpose |
|---|---|---|
| Quay (mirror-registry) | bastion, EBS 400 GB | Every image the cluster pulls |
| httpd :8080 | bastion | Serves `bootstrap/master/worker.ign` |
| HAProxy | bastion, 2 secondary IPs | API 6443, MCS 22623, ingress 80/443 |
| Route53 private zone | `corp.internal` | `api`, `api-int`, `*.apps`, `bastion` |
| EC2 interface endpoint | private subnet | Cloud controller and EBS CSI without internet |
| IAM users | one per CredentialsRequest | `credentialsMode: Manual` |

## Phases

`deploy.sh` runs these in order and records progress in `.state/`. If a phase
fails, fix the cause and run `./deploy.sh` again, it resumes from the failed
phase.

| Phase | Tool | What happens | Time |
|---|---|---|---|
| `infra` | Terraform | VPC, subnets, SGs, bastion, EIP, EBS, Route53, EC2 endpoint, node IAM roles | 3 min |
| `bastion` | Ansible | Packages, VIPs, data disk, `oc`/`openshift-install`/`oc-mirror`, Quay, httpd, HAProxy | 10 min |
| `mirror` | Ansible | One `ImageSetConfiguration`: release, 7 operators, OpenShift AI CPU images, Istio images | 2-4 h |
| `prepare` | Ansible | `install-config.yaml`, CredentialsRequests to IAM policies, manifests and UPI edits, RHCOS AMI, infra ID | 3 min |
| `iam` | Terraform | One IAM user + key per operator, rendered as manifest Secrets | 1 min |
| `ignition` | Ansible | Inject secrets, create ignition, publish on httpd, remove temporary AWS creds | 2 min |
| `nodes` | Terraform | Bootstrap, 3 masters, 2 workers with pointer ignition | 2 min |
| `bootstrap` | Ansible | `wait-for bootstrap-complete`, drop bootstrap from HAProxy | 20-40 min |
| `remove-bootstrap` | Terraform | Destroy the bootstrap instance | 1 min |
| `complete` | Ansible | Approve worker CSRs, image registry on EBS, `wait-for install-complete` | 30-60 min |
| `cluster-config` | Ansible | IDMS/CatalogSource, disable online catalogs, mirror CA for ImageStreams | 10 min |
| `post-install-best-practices` | Ansible | 8 best practices (below) + CIS remediations | 45-75 min |
| `openshift-ai` | Ansible | cert-manager, OpenShift AI 3.5, DataScienceCluster, gateway check | 15 min |

```
./deploy.sh --list              # status of every phase
./deploy.sh --from cluster-config               # re-run from a phase onwards
./deploy.sh --only post-install-best-practices  # run one phase
```

## Post-installation best practices

1. **htpasswd identity provider** (`local-users`), admin gets `cluster-admin`
2. **kubeadmin removed** only after an htpasswd admin logs in successfully
3. **Self-provisioning disabled** for authenticated users
4. **Project template** with ResourceQuota and LimitRange (default NetworkPolicies optional: `project_network_policies`)
5. **Chrony** MachineConfig pointing at Amazon Time Sync (`169.254.169.123`, reachable without internet)
6. **etcd backup** to the bastion daily, 7-day retention, first backup taken once nodes are stable
7. **Allowed registries** for CRI-O and for ImageStream imports
8. **Compliance Operator** with CIS (`ocp4-cis`, `ocp4-cis-node`), automatic remediations, rescan

### Expected CIS results

Node profiles come out `COMPLIANT`. These platform checks stay `FAIL` by design
and are documented exceptions:

| Check | Reason |
|---|---|
| `audit-log-forwarding-enabled` | Needs an external SIEM (Logging Operator + `ClusterLogForwarder`) |
| `openshift-api-server-audit-log-path` | Path is managed by the operator config in recent releases |
| `scc-limit-container-allowed-capabilities` | SCCs shipped by OpenShift AI and Istio |

## Prerequisites (on the laptop / WSL)

- Terraform >= 1.5, Ansible core >= 2.15, AWS CLI v2, `jq`, `curl`
- `~/.ssh/id_ed25519` key pair
- AWS credentials with admin rights in `us-east-1` (`aws sts get-caller-identity` works)
- vCPU quota of at least 32 for on-demand standard instances
- Red Hat pull secret from <https://console.redhat.com/openshift/install/pull-secret>

## Quick start

```bash
git clone https://github.com/<you>/ocp-aws-upi.git && cd ocp-aws-upi

mkdir -p secrets && cp ~/Downloads/pull-secret.json secrets/
cp ansible/inventory/group_vars/all/secrets.yml.example \
   ansible/inventory/group_vars/all/secrets.yml
vi ansible/inventory/group_vars/all/secrets.yml   # passwords, pull secret path

./deploy.sh
```

When it finishes, add the hosts entries it prints to
`C:\Windows\System32\drivers\etc\hosts`, run `./tunnel.sh`, and open:

- Console: `https://console-openshift-console.apps.ocp-aws.corp.internal`
- OpenShift AI: `https://rh-ai.apps.ocp-aws.corp.internal`

Log in with the `local-users` provider.

## Cost

| Resource | Hourly |
|---|---|
| 3 x m6i.xlarge masters | ~$0.58 |
| 2 x m6i.2xlarge workers | ~$0.77 |
| m6i.large bastion + EIP | ~$0.10 |
| ~1 TB gp3 + EC2 endpoint | ~$0.12 |
| **Total running** | **~$1.58/h** |

A full build costs roughly $8-10. Run `./destroy.sh` when done.

## Lessons learned (built into the code)

These all broke the first, manual build and are now handled automatically:

| Problem | Fix in this repo |
|---|---|
| Second `oc-mirror` run overwrote the catalog tag and IDMS names | One unified `ImageSetConfiguration`, one catalog, one IDMS set |
| Mirror destination without `/mirror` put images where IDMS did not point | Destination is always `docker://<registry>/mirror` |
| Gateway API (OpenShift AI dashboard) stuck: `istiod` `ImagePullBackOff` | Istio pilot and proxy images listed in `additional_images` |
| Workbench `ErrImagePull`: `x509: certificate signed by unknown authority` | Quay CA added to `image.config` `additionalTrustedCA` |
| `REGISTRY_AUTH_FILE` crashed oc-mirror's embedded registry | Unset in the mirror wrapper |
| GPU images (CUDA, ROCm) time out and fail the mirror | Accepted-failure pattern + one automatic retry |
| Large images hit the 10-minute default timeout | `--image-timeout 30m` and an 8-hour budget |
| `oc-mirror` dropped OpenShift AI's default channel | `defaultChannel: stable-3.5` |
| `terraform destroy` left CSI-created EBS volumes behind | `destroy.sh` deletes volumes tagged with the infra ID |
| Image registry Degraded on AWS without S3 | EBS PVC configured before `wait-for install-complete` |
| `stdout_callback = yaml` removed from recent Ansible | Built-in callback with `callback_result_format = yaml` |
| mirror-registry download location and flags differ by version | Tries both public URLs and detects 1.x/2.x vs 3.x flags |

## If a phase fails

Nothing needs to be cleaned up by hand. Read the error, fix the cause (often a
missing image or a timeout), and run `./deploy.sh` again: completed phases are
skipped. To inspect the cluster, `ssh ec2-user@<bastion>` then `sudo -i`;
`source /root/ocp-env.sh` sets `KUBECONFIG`.

| Symptom | Where to look |
|---|---|
| `mirror` failed | `/data/oc-mirror/logs/` and `working-dir/logs/mirroring_errors_*.txt` on the bastion |
| `bootstrap` timed out | `openshift-install gather bootstrap --dir /root/ocp --bootstrap 10.0.1.10` |
| Pod in `ImagePullBackOff` | Add the image to `additional_images`, then `./deploy.sh --from mirror` |

## Updating versions

- `ocp_version` / `ocp_channel` in `ansible/inventory/group_vars/all/main.yml`
- The Istio image digests in `additional_images` are tied to the release. After
  a version change, read the new ones from a connected cluster:
  `oc get deploy istiod-openshift-gateway -n openshift-ingress -o jsonpath='{..image}'`
- `rhoai_version` and the `rhods-operator` channel

## Security notes

- `secrets.yml`, the pull secret, Terraform state and `iam-policies/` are git-ignored.
  Never commit them; Terraform state contains the operator IAM secret keys.
- AWS credentials are copied to the bastion only for `openshift-install` and
  deleted at the end of the `ignition` phase.
- SSH to the bastion is limited to your current public IP (refreshed every run).

## Repository layout

```
deploy.sh / destroy.sh / tunnel.sh
terraform/                 single root module, phase driven by *.auto.tfvars
ansible/
  inventory/group_vars/all/  main.yml (settings), secrets.yml (git-ignored)
  playbooks/                 01-bastion ... 09-openshift-ai
  roles/                     bastion, quay, webserver, loadbalancer, mirror,
                             install_prep, ignition, install, cluster_config,
                             post_install_best_practices, openshift_ai, common
```
