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

#' Find the OSGeo4W root directory of a GRASS installation
#'
#' OSGeo4W and the QGIS standalone installer place GRASS in
#' `<root>/apps/grass/grassXY` and the shell setup script in
#' `<root>/bin/o4w_env.bat`.
#'
#' @param gisBase Path to the GRASS installation.
#'
#' @returns The root directory, or an empty string if `gisBase` is not part of
#'   an OSGeo4W layout.
#' @keywords internal
find_osgeo4w_root <- function(gisBase) {
  grass_dir <- dirname(gisBase)
  apps_dir <- dirname(grass_dir)
  root <- dirname(apps_dir)

  is_osgeo4w <- tolower(basename(grass_dir)) == "grass" &&
    tolower(basename(apps_dir)) == "apps" &&
    file.exists(file.path(root, "bin", "o4w_env.bat"))

  if (is_osgeo4w) root else ""
}

#' Parse the output of the Windows `set` command
#'
#' @param lines Character vector of `NAME=value` lines.
#'
#' @returns A named character vector of environment variable values.
#' @keywords internal
parse_set_output <- function(lines) {
  # Values may contain "=", so split only at the first one.
  lines <- lines[grepl("^[^=]+=", lines)]
  values <- sub("^[^=]+=", "", lines)
  names(values) <- sub("=.*$", "", lines)
  values
}

#' Read the environment set up by an OSGeo4W shell
#'
#' Runs the same scripts as the OSGeo4W shell and the GRASS start-up batch
#' file (`o4w_env.bat`, then the GRASS `etc/env.bat`) in a child `cmd.exe`
#' and reports the variables that they added or changed.
#'
#' @param osgeo4w_root OSGeo4W root directory.
#' @param gisBase Path to the GRASS installation.
#'
#' @returns A named character vector of environment variable values.
#' @keywords internal
read_osgeo4w_env <- function(osgeo4w_root, gisBase) {
  scripts <- c(
    file.path(osgeo4w_root, "bin", "o4w_env.bat"),
    file.path(gisBase, "etc", "env.bat")
  )
  scripts <- normalizePath(scripts[file.exists(scripts)], winslash = "\\")

  # A batch file avoids quoting a compound command line for cmd.exe. It uses
  # Windows line endings, which cmd.exe expects.
  bat <- tempfile("rgrass-osgeo4w-", fileext = ".bat")
  on.exit(unlink(bat), add = TRUE)
  marker <- "RGRASS_OSGEO4W_SCRIPTS_DONE"
  writeLines(
    c(
      "@echo off",
      "set",
      sprintf('call "%s" > NUL', scripts),
      paste("echo", marker),
      "set"
    ),
    bat,
    sep = "\r\n"
  )

  output <- suppressWarnings(
    system2(
      Sys.getenv("COMSPEC", "cmd.exe"),
      c("/d", "/c", shQuote(bat, type = "cmd")),
      stdout = TRUE,
      stderr = FALSE
    )
  )
  # The exit status is that of the final `set`, so check for the marker
  # instead to confirm that the scripts ran.
  split_at <- match(marker, output)
  if (is.na(split_at)) {
    stop("Running the OSGeo4W environment scripts failed: ", osgeo4w_root)
  }

  # Compare the environment before and after the scripts within the same
  # cmd.exe output, rather than with Sys.getenv(), so that values that cmd.exe
  # encodes differently from R are not mistaken for changes.
  changed_set_output(
    before = output[seq_len(split_at - 1L)],
    after = output[-seq_len(split_at)]
  )
}

#' Find environment variables changed between two `set` outputs
#'
#' @param before,after Character vectors of `set` output lines.
#'
#' @returns A named character vector of the variables in `after` that are not
#'   in `before` or have a different value. Names are compared without regard
#'   to case, as Windows does.
#' @keywords internal
changed_set_output <- function(before, after) {
  before <- parse_set_output(before)
  after <- parse_set_output(after)
  names(before) <- toupper(names(before))
  previous <- before[toupper(names(after))]
  after[is.na(previous) | after != previous]
}

#' Apply an OSGeo4W environment to the R session
#'
#' Sets the variables that the OSGeo4W scripts added or changed. `PATH` is not
#' replaced, because `o4w_env.bat` resets it to a minimal value that would
#' break R; instead, the entries inside the OSGeo4W installation are put in
#' front of the existing ones.
#'
#' @param osgeo4w_env Named character vector returned by `read_osgeo4w_env()`.
#'
#' @returns The value of `OSGEO4W_ROOT`, invisibly.
#' @keywords internal
apply_osgeo4w_env <- function(osgeo4w_env) {
  # Windows variable names are not case-sensitive, and `set path=...` in
  # o4w_env.bat may change the case of the name.
  var_names <- toupper(names(osgeo4w_env))
  osgeo4w_root <- osgeo4w_env[var_names == "OSGEO4W_ROOT"][1]
  stopifnot("OSGEO4W_ROOT was not set by o4w_env.bat" = !is.na(osgeo4w_root))

  # GISBASE is set by rgrass itself. R_USER is set by the GRASS env.bat for
  # R started from the shell and must not change inside a running R session.
  skip <- c("PATH", "GISBASE", "R_USER")
  vars <- osgeo4w_env[!var_names %in% skip]
  if (length(vars) > 0L) {
    do.call(Sys.setenv, as.list(vars))
  }

  path <- osgeo4w_env[var_names == "PATH"][1]
  if (!is.na(path)) {
    entries <- strsplit(path, ";", fixed = TRUE)[[1]]
    inside_root <- startsWith(
      toupper(entries),
      toupper(paste0(sub("[\\/]+$", "", osgeo4w_root), "\\"))
    )
    # Prepend in reverse so the entries keep their OSGeo4W order.
    for (entry in rev(entries[inside_root])) {
      set_path_variable("PATH", entry)
    }
  }

  invisible(unname(osgeo4w_root))
}

#' Set Windows runtime environment variables for GRASS GIS
#'
#' When R was not started from an OSGeo4W shell but `gisBase` is inside an
#' OSGeo4W or QGIS installation, the environment of that shell is set up
#' first with `read_osgeo4w_env()` and `apply_osgeo4w_env()`.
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

  if (!nzchar(OSGEO4W_ROOT)) {
    osgeo4w_root <- find_osgeo4w_root(gisBase)
    if (nzchar(osgeo4w_root)) {
      OSGEO4W_ROOT <- apply_osgeo4w_env(
        read_osgeo4w_env(osgeo4w_root, gisBase)
      )
    }
  }

  if (nzchar(OSGEO4W_ROOT)) {
    Sys.setenv(
      GRASS_PROJSHARE = file.path(OSGEO4W_ROOT, "share", "proj")
    )
  } else {
    installation <- gsub("\\\\", "/", toupper(gisBase))

    if (grepl("(OSGEO4W|QGIS).*/APPS/GRASS", installation)) {
      stop(
        "`gisBase` looks like an OSGeo4W or QGIS installation, but ",
        "bin/o4w_env.bat was not found three levels above it; ",
        "see help(initGRASS) for further details"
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
