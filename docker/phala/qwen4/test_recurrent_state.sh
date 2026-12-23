#!/bin/sh
# test_recurrent_state.sh IMAGE: run the recurrent-state CPU tests on IMAGE's installed source.
set -eu
docker run --rm --init --pull=never --network none --env NVIDIA_VISIBLE_DEVICES=none \
  -v "$(cd "$(dirname "$0")" && pwd):/recipe:ro" --entrypoint sh "$1" -ec '
    cd /sgl-workspace/sglang
    patch --batch --forward --fuzz=0 -p1 < /recipe/sglang-qwen4-recurrent-state-tests.patch
    cd test
    timeout 900 python3 -m pytest -q -p no:cacheprovider \
      registered/unit/mem_cache/test_hybrid_cache_checkpoints_level.py \
      registered/unit/mem_cache/test_mamba_donated_alloc_ratio.py \
      registered/unit/managers/test_batch_result_processor_mamba_boundary.py \
      registered/unit/managers/test_mix_with_running_mamba_track.py \
      registered/unit/managers/test_mamba_checkpoint_depth.py'
