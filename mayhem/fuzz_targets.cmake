# Injected into upstream's CMake project by mayhem/build.sh via CMAKE_PROJECT_Mergen_INCLUDE (no
# upstream file is edited). After upstream's CMakeLists.txt has declared the `lifter` target, this
# adds the fuzz harnesses built from exactly the lifter's own sources, include dirs and libraries.
# Lifter.cpp's main() is renamed so the harness can call InitFunction_and_LiftInstructions, the
# function main() hands the PE file and start address to.
cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _mergen_add_fuzz_targets)

function(_mergen_add_fuzz_targets)
  get_target_property(_srcs lifter SOURCES)
  list(FILTER _srcs INCLUDE REGEX "\\.cpp$")
  list(TRANSFORM _srcs PREPEND "${CMAKE_SOURCE_DIR}/")
  get_target_property(_incs lifter INCLUDE_DIRECTORIES)
  get_target_property(_libs lifter LINK_LIBRARIES)

  add_library(mergen_fuzz_core OBJECT ${_srcs})
  target_compile_features(mergen_fuzz_core PRIVATE cxx_std_20)
  target_include_directories(mergen_fuzz_core PRIVATE ${_incs})
  target_link_libraries(mergen_fuzz_core PRIVATE ${_libs})
  target_compile_definitions(mergen_fuzz_core PRIVATE main=mergen_lifter_main)

  separate_arguments(_engine UNIX_COMMAND "$ENV{LIB_FUZZING_ENGINE}")
  set(_lsan "${MERGEN_FUZZ_LSAN_OFF}")  # mayhem/lsan_off.cc, passed by build.sh
  add_library(mergen_standalone_main OBJECT "$ENV{STANDALONE_FUZZ_MAIN}")
  set_source_files_properties("$ENV{STANDALONE_FUZZ_MAIN}" PROPERTIES LANGUAGE C)

  foreach(_h fuzz_lifter_pe)
    set(_hsrc "${CMAKE_SOURCE_DIR}/mayhem/harnesses/${_h}.cpp")
    add_executable(${_h} ${_hsrc} ${_lsan} $<TARGET_OBJECTS:mergen_fuzz_core>)
    target_link_libraries(${_h} PRIVATE ${_libs} ${_engine})
    target_link_options(${_h} PRIVATE ${_engine})
    add_executable(${_h}-standalone ${_hsrc} ${_lsan} $<TARGET_OBJECTS:mergen_fuzz_core>
                   $<TARGET_OBJECTS:mergen_standalone_main>)
    target_link_libraries(${_h}-standalone PRIVATE ${_libs})
  endforeach()
endfunction()
