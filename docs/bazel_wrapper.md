<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Macro that keeps `tools/bazel` up to date.

`tools/BUILD.bazel`:

```starlark
load("@skyflake//:bazel_wrapper.bzl", "bazel_wrapper")

bazel_wrapper(name = "bazel_wrapper")
```

`.bazelrc`:

```
import %workspace%/.skyflake/bazelrc
```

Run `bazelisk run //tools:bazel_wrapper.update` before adding the `import`.
Bazel fails if `.skyflake/bazelrc` doesn't exist.

<a id="bazel_wrapper"></a>

## bazel_wrapper

<pre>
load("@skyflake//:bazel_wrapper.bzl", "bazel_wrapper")

bazel_wrapper(*, <a href="#bazel_wrapper-name">name</a>, <a href="#bazel_wrapper-kwargs">**kwargs</a>)
</pre>

Declares targets that update and check `tools/bazel`.

`tools/bazel` runs Bazel with the packages of the `flake` tag of the
`bazel_wrapper` extension in the root module. Bazelisk runs `tools/bazel`.
The macro must be in `tools/BUILD.bazel`.

Declares two targets:

- `<name>.update`: `bazelisk run //tools:<name>.update` writes
  `tools/bazel`.
- `<name>.test`: fails if `tools/bazel` differs from the generated script,
  or if Bazel doesn't use the options in `.skyflake/bazelrc`.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="bazel_wrapper-name"></a>name |  Prefix of the names of the targets.   |  `"bazel_wrapper"` |
| <a id="bazel_wrapper-kwargs"></a>kwargs |  Common attributes of `<name>.update` and `<name>.test`, e.g. `tags`.   |  none |


