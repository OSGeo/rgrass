test_that("set_path_variable sets an empty environment variable", {
  # Use a disposable variable so the test does not modify the real PATH.
  variable <- "RGRASS_TEST_PATH"
  # An NA value tells withr to temporarily unset the variable.
  withr::local_envvar(RGRASS_TEST_PATH = NA)

  # The first path becomes the entire value of an empty variable.
  expect_identical(
    set_path_variable(variable, "/opt/grass/bin"),
    invisible("/opt/grass/bin")
  )
  expect_identical(Sys.getenv(variable), "/opt/grass/bin")
})

test_that("set_path_variable prepends to an existing path list", {
  variable <- "RGRASS_TEST_PATH"
  # Use the platform separator (`:` on Unix and `;` on Windows) so this test
  # exercises the same path-list format used by the host operating system.
  existing <- paste(c("/usr/local/bin", "/usr/bin"), collapse = .Platform$path.sep)
  expected <- paste(c("/opt/grass/bin", existing), collapse = .Platform$path.sep)
  withr::local_envvar(RGRASS_TEST_PATH = existing)

  # GRASS paths take precedence by being inserted before existing paths.
  expect_identical(
    set_path_variable(variable, "/opt/grass/bin"),
    invisible(expected)
  )
  expect_identical(Sys.getenv(variable), expected)
})

test_that("set_path_variable does not duplicate an existing path", {
  variable <- "RGRASS_TEST_PATH"
  existing <- paste(c("/opt/grass/bin", "/usr/bin"), collapse = .Platform$path.sep)
  withr::local_envvar(RGRASS_TEST_PATH = existing)

  # Repeated initialization must not make path variables grow indefinitely.
  expect_identical(
    set_path_variable(variable, "/opt/grass/bin"),
    invisible(existing)
  )
  expect_identical(Sys.getenv(variable), existing)
})

test_that("set_path_variable compares complete path entries", {
  variable <- "RGRASS_TEST_PATH"
  existing <- "/opt/grass-old/bin"
  expected <- paste(c("/opt/grass/bin", existing), collapse = .Platform$path.sep)
  withr::local_envvar(RGRASS_TEST_PATH = existing)

  # This guards against the previous substring/regular-expression approach:
  # similarly named directories are distinct entries and both must be retained.
  expect_identical(
    set_path_variable(variable, "/opt/grass/bin"),
    invisible(expected)
  )
  expect_identical(Sys.getenv(variable), expected)
})

test_that("set_addons_path configures a custom add-on directory", {
  addon_base <- tempfile("grass-addons-")
  dir.create(addon_base)
  dir.create(file.path(addon_base, "bin"))
  dir.create(file.path(addon_base, "scripts"))
  withr::defer(unlink(addon_base, recursive = TRUE))
  withr::local_envvar(
    GRASS_ADDON_BASE = NA,
    PATH = "/usr/bin"
  )

  expect_identical(
    set_addons_path(addon_base, gv = list(major = "8", major_minor = "8.4")),
    invisible(addon_base)
  )
  expect_identical(Sys.getenv("GRASS_ADDON_BASE"), addon_base)

  expected_path <- paste(
    c(file.path(addon_base, "bin"), file.path(addon_base, "scripts"), "/usr/bin"),
    collapse = .Platform$path.sep
  )
  expect_identical(Sys.getenv("PATH"), expected_path)
})

test_that("set_addons_path adds only an existing bin directory", {
  addon_base <- tempfile("grass-addons-")
  dir.create(file.path(addon_base, "bin"), recursive = TRUE)
  withr::defer(unlink(addon_base, recursive = TRUE))
  withr::local_envvar(
    GRASS_ADDON_BASE = NA,
    PATH = "/usr/bin"
  )

  set_addons_path(addon_base, gv = list(major = "8", major_minor = "8.4"))

  expected_path <- paste(
    c(file.path(addon_base, "bin"), "/usr/bin"),
    collapse = .Platform$path.sep
  )
  expect_identical(Sys.getenv("PATH"), expected_path)
  expect_false(file.path(addon_base, "scripts") %in% strsplit(
    Sys.getenv("PATH"), .Platform$path.sep, fixed = TRUE
  )[[1]])
})

test_that("set_addons_path adds only an existing scripts directory", {
  addon_base <- tempfile("grass-addons-")
  dir.create(file.path(addon_base, "scripts"), recursive = TRUE)
  withr::defer(unlink(addon_base, recursive = TRUE))
  withr::local_envvar(
    GRASS_ADDON_BASE = NA,
    PATH = "/usr/bin"
  )

  set_addons_path(addon_base, gv = list(major = "8", major_minor = "8.4"))

  expected_path <- paste(
    c(file.path(addon_base, "scripts"), "/usr/bin"),
    collapse = .Platform$path.sep
  )
  expect_identical(Sys.getenv("PATH"), expected_path)
  expect_false(file.path(addon_base, "bin") %in% strsplit(
    Sys.getenv("PATH"), .Platform$path.sep, fixed = TRUE
  )[[1]])
})

test_that("set_addons_path ignores a missing add-on directory", {
  addon_base <- tempfile("missing-grass-addons-")
  withr::local_envvar(
    GRASS_ADDON_BASE = NA,
    PATH = "/usr/bin"
  )

  expect_null(
    set_addons_path(addon_base, gv = list(major = "8", major_minor = "8.4"))
  )
  expect_identical(Sys.getenv("GRASS_ADDON_BASE"), "")
  expect_identical(Sys.getenv("PATH"), "/usr/bin")
})

test_that("set_addons_path does not duplicate existing PATH entries", {
  addon_base <- tempfile("grass-addons-")
  bin_path <- file.path(addon_base, "bin")
  scripts_path <- file.path(addon_base, "scripts")
  dir.create(bin_path, recursive = TRUE)
  dir.create(scripts_path)
  withr::defer(unlink(addon_base, recursive = TRUE))

  existing_path <- paste(
    c(scripts_path, bin_path, "/usr/bin"),
    collapse = .Platform$path.sep
  )
  withr::local_envvar(
    GRASS_ADDON_BASE = NA,
    PATH = existing_path
  )

  set_addons_path(addon_base, gv = list(major = "8", major_minor = "8.4"))

  expect_identical(Sys.getenv("PATH"), existing_path)
})

test_that("setup_runtime_env_unix configures GRASS runtime paths", {
  gisBase <- tempfile("grass-installation-")
  addon_base <- tempfile("grass-addons-")
  dir.create(file.path(addon_base, "bin"), recursive = TRUE)
  dir.create(file.path(addon_base, "scripts"))
  withr::defer(unlink(addon_base, recursive = TRUE))
  withr::local_envvar(
    GISBASE = NA,
    GRASS_ADDON_BASE = NA,
    PATH = "/usr/bin",
    LD_LIBRARY_PATH = "/usr/lib",
    PYTHONPATH = "/usr/lib/python"
  )

  expect_invisible(
    setup_runtime_env_unix(
      gisBase = gisBase,
      addon_base = addon_base,
      gv = list(major = "8", major_minor = "8.4")
    )
  )

  expected_path <- paste(
    c(
      file.path(gisBase, "bin"),
      file.path(gisBase, "scripts"),
      file.path(addon_base, "bin"),
      file.path(addon_base, "scripts"),
      "/usr/bin"
    ),
    collapse = .Platform$path.sep
  )

  expect_identical(Sys.getenv("GISBASE"), gisBase)
  expect_identical(Sys.getenv("GRASS_ADDON_BASE"), addon_base)
  expect_identical(Sys.getenv("PATH"), expected_path)
  expect_identical(
    Sys.getenv("LD_LIBRARY_PATH"),
    paste(c(file.path(gisBase, "lib"), "/usr/lib"), collapse = .Platform$path.sep)
  )
  expect_identical(
    Sys.getenv("PYTHONPATH"),
    paste(
      c(file.path(gisBase, "etc", "python"), "/usr/lib/python"),
      collapse = .Platform$path.sep
    )
  )
})

test_that("setup_runtime_env_windows configures an OSGeo4W environment", {
  gisBase <- tempfile("grass-installation-")
  addon_base <- tempfile("grass-addons-")
  osgeo_root <- tempfile("osgeo4w-")
  dir.create(file.path(addon_base, "bin"), recursive = TRUE)
  dir.create(file.path(addon_base, "scripts"))
  dir.create(file.path(osgeo_root, "apps", "Python39"), recursive = TRUE)
  dir.create(file.path(osgeo_root, "apps", "Python312"), recursive = TRUE)
  withr::defer(unlink(addon_base, recursive = TRUE))
  withr::local_envvar(
    GISBASE = NA,
    GRASS_ADDON_BASE = NA,
    GRASS_PROJSHARE = NA,
    OSGEO4W_ROOT = osgeo_root,
    PATH = "/usr/bin",
    PYTHONPATH = "/usr/lib/python",
    PYTHONHOME = NA
  )

  expect_identical(
    setup_runtime_env_windows(
      gisBase = gisBase,
      addon_base = addon_base,
      gv = list(major = "8", major_minor = "8.4")
    ),
    osgeo_root
  )

  expected_path <- paste(
    c(
      file.path(gisBase, "extrabin"),
      file.path(gisBase, "bin"),
      file.path(gisBase, "lib"),
      file.path(addon_base, "bin"),
      file.path(addon_base, "scripts"),
      "/usr/bin"
    ),
    collapse = .Platform$path.sep
  )

  expect_identical(Sys.getenv("GISBASE"), gisBase)
  expect_identical(Sys.getenv("GRASS_ADDON_BASE"), addon_base)
  expect_identical(Sys.getenv("PATH"), expected_path)
  expect_identical(
    Sys.getenv("PYTHONPATH"),
    paste(
      c(file.path(gisBase, "etc", "python"), "/usr/lib/python"),
      collapse = .Platform$path.sep
    )
  )
  expect_identical(
    Sys.getenv("GRASS_PROJSHARE"),
    file.path(osgeo_root, "share", "proj")
  )
  expect_identical(
    Sys.getenv("PYTHONHOME"),
    file.path(osgeo_root, "apps", "Python312")
  )
})

test_that("setup_runtime_env_windows preserves OSGeo4W PYTHONHOME", {
  gisBase <- tempfile("grass-installation-")
  osgeo_root <- tempfile("osgeo4w-")
  python_home <- file.path(osgeo_root, "apps", "Python313")
  dir.create(python_home, recursive = TRUE)
  withr::defer(unlink(osgeo_root, recursive = TRUE))
  withr::local_envvar(
    OSGEO4W_ROOT = osgeo_root,
    PYTHONHOME = python_home,
    PATH = "/usr/bin",
    PYTHONPATH = NA,
    GRASS_PROJSHARE = NA
  )

  setup_runtime_env_windows(
    gisBase = gisBase,
    addon_base = tempfile("missing-grass-addons-"),
    gv = list(major = "8", major_minor = "8.4")
  )

  expect_identical(Sys.getenv("PYTHONHOME"), python_home)
})

test_that("setup_runtime_env_windows detects bundled Python", {
  gisBase <- tempfile("grass-installation-")
  dir.create(file.path(gisBase, "Python39"), recursive = TRUE)
  withr::defer(unlink(gisBase, recursive = TRUE))
  withr::local_envvar(
    OSGEO4W_ROOT = NA,
    PATH = "/usr/bin",
    PYTHONPATH = NA,
    PYTHONHOME = NA,
    GRASS_PROJSHARE = NA
  )

  setup_runtime_env_windows(
    gisBase = gisBase,
    addon_base = tempfile("missing-grass-addons-"),
    gv = list(major = "8", major_minor = "8.4")
  )

  expect_identical(
    Sys.getenv("GRASS_PROJSHARE"),
    file.path(gisBase, "share", "proj")
  )
  expect_identical(
    Sys.getenv("PYTHONHOME"),
    file.path(gisBase, "Python39")
  )
})

test_that("setup_runtime_env_windows rejects an OSGeo4W path without o4w_env.bat", {
  withr::local_envvar(OSGEO4W_ROOT = NA)

  expect_error(
    setup_runtime_env_windows(
      gisBase = "C:/OSGeo4W/apps/grass/grass85",
      addon_base = tempfile("missing-grass-addons-"),
      gv = list(major = "8", major_minor = "8.5")
    ),
    "o4w_env.bat was not found"
  )
})

# Creates <root>/apps/grass/grass85 and <root>/bin/o4w_env.bat.
local_osgeo4w_tree <- function(env = parent.frame()) {
  root <- tempfile("OSGeo4W-")
  gisBase <- file.path(root, "apps", "grass", "grass85")
  dir.create(gisBase, recursive = TRUE)
  dir.create(file.path(root, "bin"))
  file.create(file.path(root, "bin", "o4w_env.bat"))
  withr::defer(unlink(root, recursive = TRUE), envir = env)
  list(root = root, gisBase = gisBase)
}

test_that("find_osgeo4w_root finds the root of an OSGeo4W layout", {
  tree <- local_osgeo4w_tree()

  expect_identical(find_osgeo4w_root(tree$gisBase), tree$root)
})

test_that("find_osgeo4w_root requires o4w_env.bat", {
  tree <- local_osgeo4w_tree()
  unlink(file.path(tree$root, "bin", "o4w_env.bat"))

  expect_identical(find_osgeo4w_root(tree$gisBase), "")
})

test_that("find_osgeo4w_root rejects other layouts", {
  expect_identical(find_osgeo4w_root("/usr/lib/grass85"), "")
})

test_that("parse_set_output splits at the first equals sign", {
  lines <- c(
    "OSGEO4W_ROOT=C:\\OSGEO~1",
    "ODD=a=b",
    "not a variable",
    "=C:=C:\\"
  )

  expect_identical(
    parse_set_output(lines),
    c(OSGEO4W_ROOT = "C:\\OSGEO~1", ODD = "a=b")
  )
})

test_that("changed_set_output keeps new and changed variables", {
  before <- c("Path=C:\\Windows", "USERPROFILE=C:\\Users\\me", "OLD=1")
  after <- c(
    "PATH=C:\\OSGEO~1\\bin;C:\\Windows",
    "USERPROFILE=C:\\Users\\me",
    "OLD=1",
    "PROJ_DATA=C:\\OSGEO~1\\share\\proj"
  )

  expect_identical(
    changed_set_output(before, after),
    c(
      PATH = "C:\\OSGEO~1\\bin;C:\\Windows",
      PROJ_DATA = "C:\\OSGEO~1\\share\\proj"
    )
  )
})

test_that("apply_osgeo4w_env sets variables and prepends OSGeo4W PATH entries", {
  # Paths without a drive letter keep this test independent of the platform's
  # PATH separator, which is ":" outside Windows. The OSGeo4W PATH comes from
  # cmd.exe, so it always uses ";".
  existing_path <- paste(
    c("\\R\\bin", "\\Windows\\system32"),
    collapse = .Platform$path.sep
  )
  withr::local_envvar(
    OSGEO4W_ROOT = NA,
    PROJ_DATA = NA,
    PYTHONHOME = NA,
    GISBASE = "unchanged",
    R_USER = "unchanged",
    PATH = existing_path
  )
  osgeo4w_env <- c(
    OSGEO4W_ROOT = "\\OSGEO~1",
    PROJ_DATA = "\\OSGEO~1\\share\\proj",
    PYTHONHOME = "\\OSGEO~1\\apps\\Python312",
    GISBASE = "\\OSGEO~1\\apps\\grass\\grass85",
    R_USER = "\\Users\\me\\Documents\\",
    Path = paste(
      "\\OSGEO~1\\apps\\Python312\\Scripts",
      "\\OSGEO~1\\bin",
      "\\Windows\\system32",
      "\\OSGEO~10\\bin",
      "\\Program Files\\RStudio\\bin",
      sep = ";"
    )
  )

  expect_identical(apply_osgeo4w_env(osgeo4w_env), invisible("\\OSGEO~1"))

  expect_identical(Sys.getenv("OSGEO4W_ROOT"), "\\OSGEO~1")
  expect_identical(Sys.getenv("PROJ_DATA"), "\\OSGEO~1\\share\\proj")
  expect_identical(Sys.getenv("PYTHONHOME"), "\\OSGEO~1\\apps\\Python312")
  expect_identical(Sys.getenv("GISBASE"), "unchanged")
  expect_identical(Sys.getenv("R_USER"), "unchanged")

  # Only entries inside the OSGeo4W root are added, in their original order,
  # before the existing PATH. A sibling directory whose name starts with the
  # root's name is not inside the root.
  expect_identical(
    Sys.getenv("PATH"),
    paste(
      c("\\OSGEO~1\\apps\\Python312\\Scripts", "\\OSGEO~1\\bin", existing_path),
      collapse = .Platform$path.sep
    )
  )
})

test_that("setup_runtime_env_windows sets up OSGeo4W outside its shell", {
  tree <- local_osgeo4w_tree()
  withr::local_envvar(
    OSGEO4W_ROOT = NA,
    PROJ_DATA = NA,
    PYTHONHOME = NA,
    GRASS_PROJSHARE = NA,
    PYTHONPATH = NA,
    PATH = "/usr/bin"
  )
  local_mocked_bindings(
    read_osgeo4w_env = function(osgeo4w_root, gisBase) {
      c(
        OSGEO4W_ROOT = osgeo4w_root,
        PROJ_DATA = file.path(osgeo4w_root, "share", "proj"),
        PYTHONHOME = file.path(osgeo4w_root, "apps", "Python312")
      )
    }
  )

  expect_identical(
    setup_runtime_env_windows(
      gisBase = tree$gisBase,
      addon_base = tempfile("missing-grass-addons-"),
      gv = list(major = "8", major_minor = "8.5")
    ),
    tree$root
  )
  expect_identical(Sys.getenv("OSGEO4W_ROOT"), tree$root)
  expect_identical(
    Sys.getenv("GRASS_PROJSHARE"),
    file.path(tree$root, "share", "proj")
  )
  expect_identical(
    Sys.getenv("PYTHONHOME"),
    file.path(tree$root, "apps", "Python312")
  )
})

test_that("set_grass_resource_dirs skips GRASS without RuntimePaths", {
  gisBase <- tempfile("grass-installation-")
  dir.create(gisBase)
  withr::defer(unlink(gisBase, recursive = TRUE))

  expect_identical(set_grass_resource_dirs(gisBase), invisible(character()))
})

# Creates a GRASS installation whose grass.app.runtime module has a stand-in
# RuntimePaths class, and points PYTHONPATH and GRASS_PYTHON at it.
local_fake_runtime_paths <- function(class_body, env = parent.frame()) {
  python <- Sys.which(c("python3", "python"))
  python <- python[nzchar(python)][1]
  if (is.na(python)) {
    testthat::skip("Python is not available")
  }

  gisBase <- tempfile("grass-installation-")
  app_dir <- file.path(gisBase, "etc", "python", "grass", "app")
  dir.create(app_dir, recursive = TRUE)
  file.create(file.path(dirname(app_dir), "__init__.py"))
  file.create(file.path(app_dir, "__init__.py"))
  writeLines(
    c("class RuntimePaths:", paste0("    ", class_body)),
    file.path(app_dir, "runtime.py")
  )
  withr::defer(unlink(gisBase, recursive = TRUE), envir = env)
  withr::local_envvar(
    PYTHONPATH = file.path(gisBase, "etc", "python"),
    GRASS_PYTHON = python,
    .local_envir = env
  )
  gisBase
}

test_that("set_grass_resource_dirs sets the variables from RuntimePaths", {
  gisBase <- local_fake_runtime_paths(c(
    "def __init__(self, *, env, prefix, set_env_variables):",
    "    env['GISBASE'] = prefix + '/from-runtime-paths'",
    "    env['GRASS_PREFIX'] = prefix",
    "    env['GRASS_ETCDIR'] = prefix + '/etc'"
  ))
  withr::local_envvar(
    GISBASE = "unchanged",
    GRASS_PREFIX = NA,
    GRASS_ETCDIR = NA
  )

  expect_identical(
    set_grass_resource_dirs(gisBase),
    invisible(c(GRASS_PREFIX = gisBase, GRASS_ETCDIR = paste0(gisBase, "/etc")))
  )
  expect_identical(Sys.getenv("GRASS_PREFIX"), gisBase)
  expect_identical(Sys.getenv("GRASS_ETCDIR"), paste0(gisBase, "/etc"))
  # GISBASE keeps the value chosen by the user.
  expect_identical(Sys.getenv("GISBASE"), "unchanged")
})

test_that("set_grass_resource_dirs warns when RuntimePaths fails", {
  gisBase <- local_fake_runtime_paths(c(
    "def __init__(self, **kwargs):",
    "    raise RuntimeError('broken installation')"
  ))

  expect_warning(
    result <- set_grass_resource_dirs(gisBase),
    "broken installation"
  )
  expect_identical(result, character())
})
