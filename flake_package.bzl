"""Repository rule that fetches or builds the outputs of a package of a flake.

Instantiate it with `use_repo_rule` instead of the `flake_pins` extension when
`build_file_content` loads a ruleset that `flake_pins` doesn't depend on, e.g.
`rules_cc`. A repository that `use_repo_rule` creates resolves loads with the
repository mapping of the module that declares it.
"""

load("//private:flake_package.bzl", _flake_package = "flake_package")

flake_package = _flake_package
