# Phala Qwen4 LoRA image

`phala-qwen4-lora-3` layers LoRA patches over the upstream Qwen4 preview
image. The base is
`lmsysorg/sglang:qwen4@sha256:a574b8c4d271459718a64f9dacd5ba373fcd4e75ee99770abeab4203557eccbd`
and reports engine revision `cd1dc2840977f9a39c731442f09fcee9cabd2225`.
The image revision label identifies the recipe and patches. The Dockerfile
applies the patches at build time with zero fuzz and checks the source hashes
before and after patching.

S1 is the Qwen4 experiment's `sglang-qwen4-lora-hidden-dim.patch` from
[phala-models-compose](https://github.com/Phala-Network/phala-models-compose/tree/cc14fb8/research/qwen4-35b-a3b-uncensored).
It delegates LoRA module support and buffer dimensions to the Qwen text model.

S2 adds `ffn_out` at the output of each decoder FFN, before the residual
write-back. The identity site carries no base parameters and uses the existing
per-request dense LoRA backend. For the rank-1 edit, set
`target_modules` to `["o_proj", "out_proj", "ffn_out"]`, use the existing
attention factors and put `A = bᵀ` and `B = −αb` at each `ffn_out`.
Keep the default MoE runner.

The supported configuration is TP1 with DP attention and sequence parallelism
(SP) disabled. TP > 1, DP attention, and SP remain untested.

With router and shared-expert gate weights fixed for a given layer input,
`I − αbbᵀ` distributes across the weighted expert sum. Applying it to the
combined output gives the same edit in real arithmetic, with different
floating-point rounding. At TP > 1 it also distributes across the rank-local
partials. The pinned engine's Qwen4 gated residual boundaries do not install
deferred MoE finalize, so the site receives a tensor. The separate TP4 fused
decode path is gated off whenever LoRA is enabled.

When a base-only decode graph is recorded, adapter-free batches can replay it
without preparing dense LoRA metadata. Routed-expert LoRA keeps preparing its
metadata.

Fix3 reuses the packed decode metadata and token mapping when batch size,
adapter slots, ranks, scalings, and captured request width are unchanged. It
rebinds the Python batch state on a hit and invalidates the cache after adapter
slot, load, unload, or graph-buffer changes. Capture and attention-DP paths
always prepare metadata.

Gated DeltaNet also keeps its fused input projection when LoRA targets
other modules. A LoRA wrapper on either input projection selects the
separate projections.

Use the [Phala release procedure](../../../PHALA_REPOSITORY.md) and the
[single-layer v0.5.23-2 precedent](https://github.com/Phala-Network/sglang/releases/tag/phala-v0.5.23-2).

1. Merge the reviewed recipe, then create the immutable lightweight source tag
   `phala-qwen4-lora-3` at that commit. Publish a GitHub Release with the source
   inputs above.
2. Dispatch `phala-qwen4-image.yml` at that tag. The job builds offline from the
   pinned base, checks the installed source and CLI, publishes to GHCR, and
   attests the registry digest.
3. Record the workflow run and resulting `tag@sha256` in the Release. Pin the
   exact digest in Compose and qualify it on the B300 canary.

The workflow checks the installed sources, serve arguments and CPU LoRA
behavior without a model or GPU. Decoder, adapter, throughput and ingress
acceptance remain canary gates.

The release commands are run after the PR is merged at the merge commit.

```bash
repo=kingsleydon/sglang
merge_sha=<merge-commit-sha>
tag=phala-qwen4-lora-3
git push "https://github.com/$repo.git" "$merge_sha:refs/tags/$tag"
gh release create "$tag" --repo "$repo" --verify-tag --title "$tag" --notes "Qwen4 LoRA decode metadata reuse"
gh workflow run phala-qwen4-image.yml --repo "$repo" --ref "$tag"
digest=sha256:<published-image-digest>
gh attestation verify "oci://ghcr.io/kingsleydon/sglang@$digest" \
  --repo "$repo" --source-ref "refs/tags/$tag"
```

The published image is available at
`ghcr.io/kingsleydon/sglang:phala-qwen4-lora-3@sha256:fc41fcb74f867a49f9556936fa4ddeede171b60b6dd534fd3c4992a7109a6b3e`.

## `phala-qwen4-lora-4`: recurrent-state fix

**The base of record is the published image digest, not a commit.** The engine
revision `cd1dc2840977f9a39c731442f09fcee9cabd2225` is a snapshot commit that
exists only in the Git history inside the upstream image. It is not in any
public repository we know of, so the engine source cannot be fetched or rebuilt
from Git. `recurrent-state.Dockerfile` therefore starts from
`ghcr.io/kingsleydon/sglang-qwen4:phala-qwen4-lora-3@sha256:fc41fcb74f867a49f9556936fa4ddeede171b60b6dd534fd3c4992a7109a6b3e`,
and its patches are diffs against the files in that image. Keep that digest
available for as long as this image or a successor is in use.

The image replaces two scheduler files and changes nothing else. In
`phala-qwen4-lora-3`, a decode result chose the next recurrent-state slot by
predicting the following launch. A prefill on one side of a checkpoint boundary
broke the prediction, and a request that stopped one token before the next
boundary could cache the wrong state under a valid prefix. The patch backports
[Phala-Network/sglang#191](https://github.com/Phala-Network/sglang/pull/191).

Build and check it locally:

```bash
image=local/sglang-qwen4:recurrent-state
docker build --network none -f docker/phala/qwen4/recurrent-state.Dockerfile \
  --build-arg "RECIPE_REVISION=$(git rev-parse HEAD)" -t "$image" .
# Layers, config, file metadata and source hashes: only the two files may differ.
sh docker/phala/qwen4/verify_recurrent_state.sh "$image"
# CPU regression tests. The test patch is not part of the image.
sh docker/phala/qwen4/test_recurrent_state.sh "$image"
```

Release it after the PR is merged. The workflow runs only at the tag
`phala-qwen4-lora-4`, repeats the checks above before it pushes, refuses to
overwrite an existing image tag, and attests the digest. B300 acceptance of
the live image against this one is a separate gate.

```bash
repo=kingsleydon/sglang
merge_sha=<merge-commit-sha>
tag=phala-qwen4-lora-4
git push "https://github.com/$repo.git" "$merge_sha:refs/tags/$tag"
gh release create "$tag" --repo "$repo" --verify-tag --title "$tag" --notes "Qwen4 recurrent-state checkpoint fix"
gh workflow run phala-qwen4-recurrent-state-image.yml --repo "$repo" --ref "$tag"
digest=sha256:<published-image-digest>
gh attestation verify "oci://ghcr.io/kingsleydon/sglang@$digest" \
  --repo "$repo" --source-ref "refs/tags/$tag"
```
