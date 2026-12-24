# Set the GRASS resource directory environment variables

GRASS 8.6 and later find their resource directories (for example
`GRASS_ETCDIR` and `GRASS_COLORSDIR`) through environment variables and
stop with "Incomplete GRASS session" when they are missing. The `grass`
launcher sets them with `grass.app.runtime.RuntimePaths`, which knows
the directory layout of each build, so the same class is used here with
`gisBase` as the prefix. Versions without `RuntimePaths` do not need
these variables and are skipped.

## Usage

``` r
set_grass_resource_dirs(gisBase)
```

## Arguments

- gisBase:

  Path to the GRASS installation.

## Value

A named character vector of the variables that were set, invisibly.
