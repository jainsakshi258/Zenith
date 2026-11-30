import re
import sys
from pathlib import Path


def promote(
    environment: str,
    image_uri: str,
    digest: str,
    repository_root: Path = Path("."),
) -> Path:
    if environment not in {"staging", "prod"}:
        raise SystemExit(f"unsupported environment: {environment}")
    if not re.fullmatch(r"[0-9]{12}\.dkr\.ecr\.[a-z0-9-]+\.amazonaws\.com/[a-zA-Z0-9._/-]+", image_uri):
        raise SystemExit("image URI must be a valid private ECR repository URI")
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
        raise SystemExit("image digest must be sha256 followed by 64 lowercase hex characters")

    path = repository_root / "deploy" / "k8s" / "overlays" / environment / "kustomization.yaml"
    content = path.read_text(encoding="utf-8")
    updated = re.sub(r"(?m)^(\s*newName:\s*).+$", rf"\g<1>{image_uri}", content)
    updated, digest_count = re.subn(
        r"(?m)^(\s*digest:\s*)sha256:[0-9a-f]{64}$",
        rf"\g<1>{digest}",
        updated,
    )
    if updated == content or digest_count != 1:
        raise SystemExit(f"could not update exactly one image URI and digest in {path}")
    path.write_text(updated, encoding="utf-8")
    print(f"Promoted {image_uri}@{digest} to {environment} in {path}")
    return path


def main() -> None:
    if len(sys.argv) != 4:
        raise SystemExit("usage: promote.py <staging|prod> <image-uri> <sha256:digest>")

    environment, image_uri, digest = sys.argv[1:]
    promote(environment, image_uri, digest)


if __name__ == "__main__":
    main()
