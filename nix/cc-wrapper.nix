{
  clang,
  mpvLib,
  writeShellScriptBin,
}:
# Blood clears LD_LIBRARY_PATH before running test binaries, so a binary linked with
# `-lmpv` cannot find libmpv.so.2 unless it carries an RPATH. BLOOD_CC is the one setting
# Blood always uses to invoke the C compiler, so wrap clang and add the mpv library
# directory as a RUNPATH on link steps. Build outputs and test binaries then run both
# inside and outside the Nix sandbox without LD_LIBRARY_PATH.
writeShellScriptBin "blood-mp-clang" ''
  link=1
  input=0
  for arg in "$@"; do
    case "$arg" in
      -c|-S|-E|-M|-MM|-fsyntax-only|--version|--help)
        link=0
        ;;
      -)
        input=1
        ;;
      -*)
        ;;
      *)
        input=1
        ;;
    esac
  done
  if [ "$link" = 1 ] && [ "$input" = 1 ]; then
    exec ${clang}/bin/clang "$@" -Wl,-rpath,${mpvLib}/lib
  else
    exec ${clang}/bin/clang "$@"
  fi
''
