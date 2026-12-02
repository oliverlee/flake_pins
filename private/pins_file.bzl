"""Repository rule that writes the pinned store paths of a flake."""

visibility("//...")

def _pins_file_impl(rctx):
    rctx.file("pins.json", rctx.attr.content, executable = False)
    rctx.file("BUILD.bazel", 'exports_files(["pins.json"])\n', executable = False)

pins_file = repository_rule(
    implementation = _pins_file_impl,
    attrs = {
        "content": attr.string(
            mandatory = True,
            doc = "JSON of the NAR hash of the flake directory and the " +
                  "store paths of the packages of the flake",
        ),
    },
    doc = "Writes the pinned store paths of the packages of a flake to " +
          "`pins.json`",
)
