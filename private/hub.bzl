"""Repository rule for the hub repository of a flake."""

visibility("//...")

_ALIAS = """
alias(
    name = "{name}",
    actual = "@{repo}//:{name}",
    visibility = ["//visibility:public"],
)
"""

def _hub_impl(rctx):
    rctx.file("BUILD.bazel", "", executable = False)
    for package, targets in rctx.attr.targets.items():
        rctx.file(
            "{}/BUILD.bazel".format(package),
            "".join([
                _ALIAS.format(name = t, repo = rctx.attr.repos[package])
                for t in targets
            ]),
            executable = False,
        )

hub = repository_rule(
    implementation = _hub_impl,
    attrs = {
        "repos": attr.string_dict(
            mandatory = True,
            doc = "Repository of each package",
        ),
        "targets": attr.string_list_dict(
            mandatory = True,
            doc = "Targets of each package to alias",
        ),
    },
    doc = (
        "Aliases the targets of each package of a flake. A package's " +
        "repository is fetched only when one of its targets is used."
    ),
)
