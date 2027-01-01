"""Configure this disposable CI checkout for a device archive that will be signed later."""
from pathlib import Path


def configure(root):
    # The pinned rules_apple version omits codesign with disable_legacy_signing but still
    # requires a profile for its separate embedding step. Omit only that step for unsigned
    # targets. Leave all checks intact for normal, signed Apple builds.
    rules = root / 'build-system/bazel-rules/rules_apple/apple/internal/ios_rules.bzl'
    original = rules.read_text()
    condition = 'if platform_prerequisites.platform.is_device'
    block = ''':
        processor_partials.append(
            partials.provisioning_profile_partial('''
    before = condition + block
    after = condition + ' and "disable_legacy_signing" not in platform_prerequisites.features' + block
    if original.count(before) != 6:
        raise RuntimeError('Review profile embedding for the new rules_apple version')
    rules.write_text(original.replace(before, after))
    with (root / '.bazelrc').open('a') as rc:
        rc.write('\nbuild --features=disable_legacy_signing --//Telegram:disableProvisioningProfiles\n')


if __name__ == '__main__':
    configure(Path.cwd())
