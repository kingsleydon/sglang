"""Give the qualified GHCR manifest the Git release tag and read it back."""

import argparse
import base64
import hashlib
import json
import os
import re
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from image import QWEN4_TAG, QWEN_TAG, TAG

parser = argparse.ArgumentParser(description=__doc__)
models = parser.add_mutually_exclusive_group()
models.add_argument("--qwen38", action="store_true")
models.add_argument("--qwen4", action="store_true")
models.add_argument("--deepseek-fork", action="store_true")
parser.add_argument("digest")
args = parser.parse_args()

repo = (
    "kingsleydon/sglang"
    if args.qwen38 or args.qwen4 or args.deepseek_fork
    else "phala-network/sglang"
)
tag = (
    "sglang-v1.0.0-phala-deepseek-v4.1-tp2-r7-rc1"
    if args.deepseek_fork
    else QWEN4_TAG if args.qwen4 else QWEN_TAG if args.qwen38 else TAG
)
registry = "https://ghcr.io"
digest = args.digest
ref = (
    "refs/heads/phala/lora-v2-r7-image"
    if args.deepseek_fork
    else f"refs/tags/{tag}"
)
if not re.fullmatch(r"sha256:[a-f0-9]{64}", digest) or os.environ["GITHUB_REF"] != ref:
    raise ValueError(f"Expected {ref} and a full manifest digest")
auth = f"{os.environ['GITHUB_ACTOR']}:{os.environ['GH_TOKEN']}".encode()
request = Request(
    f"{registry}/token?service=ghcr.io&scope=repository:{repo}:pull,push",
    headers={"Authorization": "Basic " + base64.b64encode(auth).decode()},
)
with urlopen(request, timeout=30) as response:
    token = json.load(response)["token"]
headers = {
    "Authorization": f"Bearer {token}",
    "Accept": ", ".join(
        (
            "application/vnd.oci.image.manifest.v1+json",
            "application/vnd.docker.distribution.manifest.v2+json",
            "application/vnd.oci.image.index.v1+json",
            "application/vnd.docker.distribution.manifest.list.v2+json",
        )
    ),
}
url = f"{registry}/v2/{repo}/manifests/"


def manifest(ref):
    with urlopen(Request(url + ref, headers=headers), timeout=30) as response:
        data = response.read()
        observed = "sha256:" + hashlib.sha256(data).hexdigest()
        if response.headers["Docker-Content-Digest"] != observed:
            raise ValueError("Registry returned a mismatched manifest digest")
        return observed, data, response.headers.get_content_type()


observed, data, media_type = manifest(digest)
if observed != digest or media_type not in (
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.v2+json",
):
    raise ValueError("Expected the verified single-platform manifest")
try:
    existing = manifest(tag)[0]
except HTTPError as err:
    if err.code != 404 or not any(
        e["code"] == "MANIFEST_UNKNOWN" for e in json.load(err)["errors"]
    ):
        raise
    request = Request(
        url + tag,
        data=data,
        method="PUT",
        headers={**headers, "Content-Type": media_type},
    )
    with urlopen(request, timeout=30) as response:
        if (
            response.status != 201
            or response.headers["Docker-Content-Digest"] != digest
        ):
            raise ValueError(
                "GHCR did not confirm publication of the verified manifest"
            )
else:
    if existing != digest:
        raise ValueError(f"Refusing to replace {tag}@{existing} with {digest}")
if manifest(tag)[0] != digest:
    raise ValueError("GHCR release tag does not resolve to the qualified image")
print(f"ghcr.io/{repo}:{tag}@{digest}")
