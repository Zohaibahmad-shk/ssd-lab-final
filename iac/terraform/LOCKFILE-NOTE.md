# .terraform.lock.hcl — NOTE (not generated)

This directory does NOT contain a `.terraform.lock.hcl` file, and that is
deliberate.

The lock file is produced by `terraform init`, which downloads the
provider binaries and records their exact versions and hashes. Terraform
is NOT installed in the environment where this phase was written
(verified: `which terraform` returns nothing on 23 Dec 2026), and no
provider was downloaded, so no lock file could be generated honestly.

On the laptop, run:

    terraform init

That creates `.terraform.lock.hcl` in this directory. Commit it to the
repo once generated — it pins the provider versions (kubernetes ~> 2.35,
null ~> 3.2, local ~> 2.5, see providers.tf) so every later run uses the
same binaries.

Do NOT hand-write a lock file: the hashes in it must come from the real
provider downloads, and a fabricated one would fail `terraform init`
verification.
