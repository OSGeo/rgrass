#' Get the home path environment variable
#'
#' @param home path to the home directory
#' @returns invisible home path
#' @keywords internal
set_home_path <- function(home = NULL) {
  if (is.null(home)) {
    home <- if (.Platform$OS.type == "windows") {
      Sys.getenv("USERPROFILE")
    } else {
      Sys.getenv("HOME")
    }
  }

  Sys.setenv(HOME = home)
  invisible(home)
}

#' Prepend a path to an environment variable
#'
#' Adds a path to a path-list environment variable unless that exact path is
#' already present.
#'
#' @param variable_name Name of the environment variable.
#' @param install_path Path to prepend.
#'
#' @returns The updated environment-variable value, invisibly.
#' @keywords internal
set_path_variable <- function(variable_name, install_path) {
  env_variable <- Sys.getenv(variable_name)

  existing_paths <- if (nzchar(env_variable)) {
    strsplit(env_variable, .Platform$path.sep, fixed = TRUE)[[1]]
  } else {
    character()
  }

  if (!install_path %in% existing_paths) {
    updated_paths <- paste(
      c(install_path, existing_paths),
      collapse = .Platform$path.sep
    )

    do.call(
      Sys.setenv,
      stats::setNames(list(updated_paths), variable_name)
    )
  }

  invisible(Sys.getenv(variable_name))
}

#' Set the path to GRASS add-ons directory
#'
#' @param addon_base path to the GRASS addons directory
#'
#' @returns The configured add-on path invisibly, or `NULL` if the directory
#'   does not exist.
#' @keywords internal
set_addons_path <- function(addon_base = NULL, gv) {
  if (is.null(addon_base)) {
    addon_base <- if (.Platform$OS.type == "windows") {
      file.path(Sys.getenv("APPDATA"), paste0("GRASS", gv$major), "addons")
    } else if (Sys.info()[["sysname"]] == "Darwin") {
      file.path(Sys.getenv("HOME"), "Library", "GRASS", gv$major_minor, "Addons")
    } else {
      file.path(Sys.getenv("HOME"), paste0(".grass", gv$major), "addons")
    }
  }

  if (!dir.exists(addon_base)) {
    return(invisible(NULL))
  }

  Sys.setenv(GRASS_ADDON_BASE = addon_base)

  bin_path <- file.path(addon_base, "bin")
  scripts_path <- file.path(addon_base, "scripts")

  if (dir.exists(scripts_path)) {
    set_path_variable("PATH", scripts_path)
  }

  if (dir.exists(bin_path)) {
    set_path_variable("PATH", bin_path)
  }

  invisible(addon_base)
}

#' Set Unix runtime environment variables for GRASS GIS
#'
#' @param gisBase Path to the GRASS installation.
#' @param addon_base Optional path to the GRASS add-ons directory.
#' @param gv Cumulative GRASS version strings returned by `grass_version()`.
#'
#' @returns `NULL`, invisibly.
#' @keywords internal
setup_runtime_env_unix <- function(gisBase, addon_base = NULL, gv) {
  Sys.setenv(GISBASE = gisBase)

  # Configure add-ons first because subsequent calls prepend the core GRASS
  # directories, giving the installed modules precedence over add-ons.
  set_addons_path(addon_base, gv)

  # Calls are intentionally in reverse order because each path is prepended.
  set_path_variable("PATH", file.path(gisBase, "scripts"))
  set_path_variable("PATH", file.path(gisBase, "bin"))
  set_path_variable("LD_LIBRARY_PATH", file.path(gisBase, "lib"))
  set_path_variable("PYTHONPATH", file.path(gisBase, "etc", "python"))

  invisible(NULL)
}

#' Set Windows runtime environment variables for GRASS GIS
#'
#' @param gisBase Path to the GRASS installation.
#' @param addon_base Optional path to the GRASS add-ons directory.
#' @param gv Cumulative GRASS version strings returned by `grass_version()`.
#'
#' @returns The value of `OSGEO4W_ROOT`, invisibly.
#' @keywords internal
setup_runtime_env_windows <- function(gisBase, addon_base = NULL, gv) {
  Sys.setenv(GISBASE = gisBase)

  OSGEO4W_ROOT <- Sys.getenv("OSGEO4W_ROOT")

  if (nzchar(OSGEO4W_ROOT)) {
    Sys.setenv(
      GRASS_PROJSHARE = file.path(OSGEO4W_ROOT, "share", "proj")
    )
  } else {
    installation <- gsub("\\\\", "/", toupper(gisBase))

    if (grepl("OSGEO4W.*/APPS/GRASS", installation)) {
      stop(
        "NOTE: If using OSGeo4W GRASS, start R in the OSGeo4W shell,\n",
        "see help(initGRASS) for further details"
      )
    }

    if (grepl("QGIS.*/APPS/GRASS", installation)) {
      stop(
        paste(
          "NOTE: If using Windows standalone QGIS GRASS, start R in the QGIS",
          "standalone OSGeo4W shell, see help(initGRASS) for further details",
          sep = "\n"
        )
      )
    }

    Sys.setenv(
      GRASS_PROJSHARE = file.path(gisBase, "share", "proj")
    )
  }

  # Configure add-ons first because subsequent calls prepend the core GRASS
  # directories, giving the installed modules precedence over add-ons.
  set_addons_path(addon_base, gv)

  # Calls are intentionally in reverse order because each path is prepended.
  set_path_variable("PATH", file.path(gisBase, "lib"))
  set_path_variable("PATH", file.path(gisBase, "bin"))
  set_path_variable("PATH", file.path(gisBase, "extrabin"))
  set_path_variable("PYTHONPATH", file.path(gisBase, "etc", "python"))

  if (nzchar(OSGEO4W_ROOT)) {
    # The OSGeo4W shell normally provides PYTHONHOME. Preserve that value so
    # it stays aligned with the Python version used by the installation. When
    # it is absent, use the newest bundled Python rather than assuming 3.7.
    if (!nzchar(Sys.getenv("PYTHONHOME"))) {
      python_homes <- list.dirs(
        file.path(OSGEO4W_ROOT, "apps"),
        recursive = FALSE,
        full.names = TRUE
      )
      python_homes <- python_homes[
        grepl("^Python[0-9]+$", basename(python_homes))
      ]

      if (length(python_homes) > 0L) {
        python_versions <- as.integer(sub("^Python", "", basename(python_homes)))
        Sys.setenv(PYTHONHOME = python_homes[which.max(python_versions)])
      }
    }
  } else {
    python_dirs <- list.files(gisBase, pattern = "Python")

    if (length(python_dirs) > 0L) {
      Sys.setenv(PYTHONHOME = file.path(gisBase, python_dirs[1]))
    }
  }

  invisible(OSGEO4W_ROOT)
}

#' Set the GRASS resource directory environment variables
#'
#' GRASS 8.6 and later find their resource directories (for example
#' `GRASS_ETCDIR` and `GRASS_COLORSDIR`) through environment variables and stop
#' with "Incomplete GRASS session" when they are missing. The `grass` launcher
#' sets them with `grass.app.runtime.RuntimePaths`, which knows the directory
#' layout of each build, so the same class is used here with `gisBase` as the
#' prefix. Versions without `RuntimePaths` do not need these variables and are
#' skipped.
#'
#' @param gisBase Path to the GRASS installation.
#'
#' @returns A named character vector of the variables that were set,
#'   invisibly.
#' @keywords internal
set_grass_resource_dirs <- function(gisBase) {
  runtime_module <- file.path(
    gisBase, "etc", "python", "grass", "app", "runtime.py"
  )
  if (!file.exists(runtime_module)) {
    return(invisible(character()))
  }

  script <- tempfile("rgrass-runtime-paths-", fileext = ".py")
  on.exit(unlink(script), add = TRUE)
  writeLines(
    c(
      "import sys",
      "from grass.app.runtime import RuntimePaths",
      "env = {}",
      "RuntimePaths(env=env, prefix=sys.argv[1], set_env_variables=True)",
      "for name, value in env.items():",
      "    print(f'{name}={value}')"
    ),
    script
  )

  output <- suppressWarnings(
    system2(
      Sys.getenv("GRASS_PYTHON"),
      shQuote(c(script, gisBase)),
      stdout = TRUE,
      stderr = TRUE
    )
  )
  status <- attr(output, "status")
  if (!is.null(status) && status != 0L) {
    warning(
      "Could not get the GRASS resource directories from ",
      "grass.app.runtime.RuntimePaths:\n",
      paste(output, collapse = "\n"),
      call. = FALSE
    )
    return(invisible(character()))
  }

  output <- output[grepl("^[A-Z_]+=", output)]
  vars <- sub("^[A-Z_]+=", "", output)
  names(vars) <- sub("=.*$", "", output)

  # GISBASE is set from the `gisBase` argument, which the user chose.
  vars <- vars[names(vars) != "GISBASE"]
  if (length(vars) > 0L) {
    do.call(Sys.setenv, as.list(vars))
  }

  invisible(vars)
}
