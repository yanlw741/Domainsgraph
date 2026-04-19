(lang dune 3.16)

(name domainsgraph)

(generate_opam_files true)

(source
 (github yanlw741/domainsgraph))

(authors "LingWei Yan")

(maintainers "LingWei Yan")

(license MIT)

(documentation "https://github.com/yanlw741/domainsgraph#readme")

(package
 (name domainsgraph)
 (synopsis
  "Parallel task dependency graphs on OCaml 5 domains (with optional incremental runs)")
 (description
  "Build a DAG (and branches, groups, loops), attach typed results via Dict keys, and execute with a work-stealing pool backed by Saturn channels and domain-local await.")
 (depends
  (ocaml
   (>= 5.1))
  dune
  saturn
  domain-local-await)
 (tags
  ("dag" "parallel" "domains" "multicore" "scheduler" "incremental")))
