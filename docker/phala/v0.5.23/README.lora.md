# v0.5.23 Triton V2 LoRA release

`phala-v0.5.23-3` overlays the four LoRA source files from the reviewed backport
onto the pinned `phala-v0.5.23-1` image. The build verifies the original sources,
and the workflow compares the installed files with the release commit and runs
CPU regressions. `phala-v0.5.23-2` is the separate B300 BF16-Q release.

Use the reviewed backport head descended from `35f00f8`, so the source release
and image both describe the `-1` engine plus the LoRA fixes. After release
approval, select the repository and package using one of these pairs.

```sh
# Organization publication when Actions is available
repo=Phala-Network/sglang
package=ghcr.io/phala-network/sglang

# Personal-fork publication when organization Actions is unavailable
repo=kingsleydon/sglang
package=ghcr.io/kingsleydon/sglang
```

Use the selected repository for the tag, GitHub Release, workflow dispatch and
attestation. The workflow authenticates its GHCR tag lookup with its own
token. GHCR must grant the selected repository's workflow write access to
the package. The published fork image is available at
`ghcr.io/kingsleydon/sglang:phala-v0.5.23-3@sha256:ad3fd2131d2b251f778f8743996c1edf71c87e0aa0fc7714c1b6d93f7d14eb5e`.

```sh
set -eu
tag=phala-v0.5.23-3
release_commit=$(git rev-parse refs/heads/phala/qwen3.8-lora-prep-reuse)
git push "https://github.com/$repo.git" "$release_commit:refs/tags/$tag"
gh release create "$tag" --repo "$repo" --verify-tag --title "Phala SGLang $tag" \
  --notes "Triton V2 decode LoRA metadata backport. Source commit $release_commit."
gh workflow run phala-source-check.yml --repo "$repo" --ref "$tag"
gh run list --repo "$repo" --workflow phala-source-check.yml --branch "$tag" --event workflow_dispatch
```

After the release job passes, copy the digest from its summary into `DIGEST` and
verify the attestation before using the immutable reference in a canary.

```sh
gh attestation verify "oci://$package@$DIGEST" --repo "$repo"
docker pull "$package:$tag@$DIGEST"
```
