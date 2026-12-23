# The live phala-qwen4-lora-3 image plus the recurrent-state checkpoint fix, and
# nothing else. verify_recurrent_state.sh proves the second half.
FROM ghcr.io/kingsleydon/sglang-qwen4:phala-qwen4-lora-3@sha256:fc41fcb74f867a49f9556936fa4ddeede171b60b6dd534fd3c4992a7109a6b3e AS patched
COPY docker/phala/qwen4/sglang-qwen4-recurrent-state.patch /tmp/recurrent-state.patch
RUN set -eu; \
    cd /sgl-workspace/sglang; \
    printf '%s\n' \
        '4890b15b44b23eb1eb1771e08b7eb24dbd7b24b6401c6be822893cf1f0448e28  python/sglang/srt/managers/schedule_batch.py' \
        '4eacc52fd12f77fa3a697979c2d28f8857f98c7b513f22a5431d18416baca431  python/sglang/srt/managers/scheduler_components/batch_result_processor.py' \
        | sha256sum -c -; \
    patch --batch --forward --fuzz=0 -p1 < /tmp/recurrent-state.patch; \
    printf '%s\n' \
        '79074426f35caf770775e4dfc44acf34d24a3d05fbacf86a7b4c28ad13da3566  python/sglang/srt/managers/schedule_batch.py' \
        '3fd6a04eec1ac38af114061405066551d2319bd176d40f6da6f0396cd3242cc1  python/sglang/srt/managers/scheduler_components/batch_result_processor.py' \
        | sha256sum -c -

FROM ghcr.io/kingsleydon/sglang-qwen4:phala-qwen4-lora-3@sha256:fc41fcb74f867a49f9556936fa4ddeede171b60b6dd534fd3c4992a7109a6b3e
ARG RECIPE_REVISION
LABEL org.opencontainers.image.revision="$RECIPE_REVISION" \
      org.opencontainers.image.version="phala-qwen4-lora-4"
COPY --from=patched /sgl-workspace/sglang/python/sglang/srt/managers/schedule_batch.py \
    /sgl-workspace/sglang/python/sglang/srt/managers/schedule_batch.py
COPY --from=patched /sgl-workspace/sglang/python/sglang/srt/managers/scheduler_components/batch_result_processor.py \
    /sgl-workspace/sglang/python/sglang/srt/managers/scheduler_components/batch_result_processor.py
