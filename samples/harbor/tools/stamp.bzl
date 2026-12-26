"""Writes one config file per region, stamped with the build's commit."""

StampInfo = provider(
    doc = "Where each region's config was written.",
    fields = {
        "configs": "dict from region to its File",
        "default": "the region used when none is asked for",
    },
)

_TOOLCHAIN = "//tools:stamp_toolchain_type"

def _output_name(label, region):
    """Returns `<target>/<region>.yaml`."""
    return "{}/{}.yaml".format(label.name, region)

def _stamped_config_impl(ctx):
    if not ctx.attr.regions:
        fail("%s: `regions` can't be empty" % ctx.label)

    stamper = ctx.toolchains[_TOOLCHAIN].stamper
    configs = {}

    for region, zone in ctx.attr.regions.items():
        out = ctx.actions.declare_file(_output_name(ctx.label, region))

        args = ctx.actions.args()
        args.add("--template", ctx.file.src)
        args.add("--zone", zone)
        args.add_all(ctx.attr.vars.items(), before_each = "--var")
        args.add("--out", out)

        # `info_file` holds the commit, so a new commit reruns this action.
        ctx.actions.run(
            executable = stamper,
            arguments = [args],
            inputs = [ctx.file.src, ctx.info_file],
            outputs = [out],
            mnemonic = "StampConfig",
            progress_message = "Stamping %{label} for " + region,
        )
        configs[region] = out

    return [
        DefaultInfo(files = depset(configs.values())),
        StampInfo(
            configs = configs,
            default = sorted(configs)[0],
        ),
    ]

stamped_config = rule(
    implementation = _stamped_config_impl,
    doc = "Renders `src` once per region.",
    attrs = {
        "src": attr.label(allow_single_file = [".yaml"], mandatory = True),
        "regions": attr.string_dict(doc = "Region to zone."),
        "vars": attr.string_dict(default = {}),
        "_info": attr.label(default = "//tools:build_info"),
    },
    toolchains = [_TOOLCHAIN],
)

def config_matrix(name, src, stages = ["dev", "prod"], **kwargs):
    """Declares one `stamped_config` per stage."""
    for stage in stages:
        stamped_config(
            name = "%s_%s" % (name, stage),
            src = src,
            vars = {"stage": stage},
            **kwargs
        )
