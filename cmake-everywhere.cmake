# cmake-everywhere: one find_package() call, everything below it resolved.
#
# Included before project() through CMAKE_PROJECT_TOP_LEVEL_INCLUDES, which
# is the only place a dependency provider may be installed. From then on
# every find_package() in the whole configuration -- including the ones a
# third-party project makes inside itself -- is offered to this provider
# first. That is what keeps a consumer's CMakeLists at one call: freetype's
# own find_package(ZLIB) is answered here rather than in the consumer.

# In a policy scope of its own, because this file is included into somebody
# else's project and cmake_minimum_required sets the policy version of the
# scope it runs in. Saying 3.24 there turned off, for the whole project that
# included this, everything CMake decided after 3.24 -- CMP0155 among them,
# which is what makes a target's own C++ sources scanned for module imports.
# A program that imports a module from a library found here then compiled
# with no module map at all: "module 'skiff.widgets' not found", from a
# build that had just scanned and compiled that very module.
#
# The functions below are defined inside this scope and keep these policies,
# which are the ones they were written against. What the caller gets back is
# what the caller had.
cmake_policy(PUSH)
# And up to whatever CMake is running: the range's maximum is the version
# whose policies are set to NEW, so this asks for 3.24 at least and takes the
# newest behaviour the CMake in hand has. Written as the version rather than
# as a number to keep up to date -- a hard-coded maximum is a decision that
# stops being made the day it is written.
cmake_minimum_required(VERSION 3.24...${CMAKE_VERSION})
include_guard(GLOBAL)

set(CME_DIR "${CMAKE_CURRENT_LIST_DIR}" CACHE INTERNAL "cmake-everywhere root")

# A cross build's assembler: the C compiler's target where the toolchain
# says none for ASM. CMake keeps a target for each language, and a toolchain
# naming C's and C++'s only left the assembly a library brings (Boost.Context's
# for aarch64) to clang with no target -- the build machine's assembler.
foreach(cme_asm IN ITEMS ASM ASM-ATT)
  if(CMAKE_C_COMPILER_TARGET AND NOT CMAKE_${cme_asm}_COMPILER_TARGET)
    set(CMAKE_${cme_asm}_COMPILER_TARGET "${CMAKE_C_COMPILER_TARGET}")
  endif()
endforeach()

# Fetched sources land in the build directory, the way anything a build
# fetches does, unless somebody asks for them to be kept outside it. Kept,
# a second build directory does not fetch Skia's 65 MiB again and deleting
# one does not throw the fetching away.
#
# Off unless asked for, for the reason the store below is off: a directory
# that outlives the build, that another build reads, and that grows without
# anyone deciding to keep it, is not something to make for someone. Nothing
# can be reused wrongly out of it -- every source is checked against a digest
# or named by a commit -- so what it costs is disk, and whose disk it is is
# not this file's decision.
#
# Four ways to ask, in this order:
#
#   -DCME_SOURCES=/path      keep them here
#   -DCME_SOURCES_ENABLED=ON keep them in the default location
#   CME_SOURCES=/path        the same, from the environment, for a machine
#   CME_SOURCES=ON           where every build should keep them
#
# CPM is what reads the answer, as CPM_SOURCE_CACHE. A value already set
# there is left alone: the caller said where, or this is a build with no
# network that was handed its sources and is reading them from where they
# were put.
set(CME_SOURCES "" CACHE PATH
  "Where fetched sources are kept between builds, or empty for none")
option(CME_SOURCES_ENABLED
  "Keep fetched sources between builds, in the default location" OFF)
if(NOT CME_SOURCES AND DEFINED ENV{CME_SOURCES})
  set(cme_sources_env "$ENV{CME_SOURCES}")
  if(cme_sources_env MATCHES "^(1|ON|on|YES|yes|TRUE|true)$")
    set(CME_SOURCES_ENABLED ON)
  elseif(NOT cme_sources_env MATCHES "^(0|OFF|off|NO|no|FALSE|false)$")
    set(CME_SOURCES "${cme_sources_env}" CACHE PATH "" FORCE)
  endif()
  unset(cme_sources_env)
endif()
if(NOT CPM_SOURCE_CACHE AND NOT DEFINED ENV{CPM_SOURCE_CACHE})
  if(CME_SOURCES)
    set(CPM_SOURCE_CACHE "${CME_SOURCES}"
        CACHE PATH "Where fetched sources are kept")
  elseif(CME_SOURCES_ENABLED AND DEFINED ENV{XDG_CACHE_HOME})
    set(CPM_SOURCE_CACHE "$ENV{XDG_CACHE_HOME}/cmake-everywhere/sources"
        CACHE PATH "Where fetched sources are kept")
  elseif(CME_SOURCES_ENABLED AND DEFINED ENV{HOME})
    set(CPM_SOURCE_CACHE "$ENV{HOME}/.cache/cmake-everywhere/sources"
        CACHE PATH "Where fetched sources are kept")
  elseif(CME_SOURCES_ENABLED)
    message(WARNING
      "cmake-everywhere: CME_SOURCES_ENABLED is on and there is no HOME or "
      "XDG_CACHE_HOME to keep sources in. Name one with -DCME_SOURCES=")
  endif()
  if(CPM_SOURCE_CACHE)
    message(STATUS
      "cmake-everywhere: fetched sources are kept in ${CPM_SOURCE_CACHE}")
  endif()
endif()

# Compiling is the expensive part, not fetching. A compiler cache makes a
# second build of the same library a copy rather than a compile, which is the
# difference between a minute and half an hour on something like Skia. Ports
# are given it; the project doing the consuming is left exactly as it
# configured itself.
# Built libraries, kept outside any build directory and found again by what
# they were built from.
#
# The name of an entry is a hash of everything that could have changed the
# result: which library, at which version, from which archive, with which
# features, with which options, by which compiler for which target with which
# flags -- and the same for everything underneath it. Two configurations that
# differ anywhere differ in the name, so a hit is a hit on the same thing
# rather than on the same words.
#
# What must never happen is a hit on something that is not the same. So when
# in doubt an input goes into the hash: a hash that is too specific costs a
# rebuild, and one that is not specific enough costs an afternoon.
# The store is off unless it is asked for. A directory that outlives the
# build, that another build reads from, and that grows without anyone
# deciding to keep it, is not something to switch on for someone by default:
# a wrong reuse is the one failure this mechanism can cause and it is the
# expensive one. Asked for, it is stated in the log.
#
# Three ways to ask, in this order:
#
#   -DCME_STORE=/path      keep them here
#   -DCME_STORE_ENABLED=ON keep them in the default location
#   CME_STORE=/path        the same, from the environment, for a machine
#   CME_STORE=ON           where every build should use one
#
set(CME_STORE "" CACHE PATH
  "Where built libraries are kept between builds, or empty for none")
option(CME_STORE_ENABLED
  "Keep built libraries between builds, in the default location" OFF)
if(NOT CME_STORE AND DEFINED ENV{CME_STORE})
  set(cme_store_env "$ENV{CME_STORE}")
  if(cme_store_env MATCHES "^(1|ON|on|YES|yes|TRUE|true)$")
    set(CME_STORE_ENABLED ON)
  elseif(NOT cme_store_env MATCHES "^(0|OFF|off|NO|no|FALSE|false)$")
    set(CME_STORE "${cme_store_env}" CACHE PATH "" FORCE)
    message(STATUS
      "cmake-everywhere: built libraries are kept in ${CME_STORE}, which "
      "CME_STORE in the environment names")
  endif()
  unset(cme_store_env)
endif()
if(NOT CME_STORE AND CME_STORE_ENABLED)
  if(DEFINED ENV{XDG_CACHE_HOME})
    set(CME_STORE "$ENV{XDG_CACHE_HOME}/cmake-everywhere/store" CACHE PATH "" FORCE)
  elseif(DEFINED ENV{HOME})
    set(CME_STORE "$ENV{HOME}/.cache/cmake-everywhere/store" CACHE PATH "" FORCE)
  else()
    message(WARNING
      "cmake-everywhere: CME_STORE_ENABLED is on and there is no HOME or "
      "XDG_CACHE_HOME to put a store in. Name one with -DCME_STORE=")
  endif()
  if(CME_STORE)
    message(STATUS
      "cmake-everywhere: built libraries are kept in ${CME_STORE}")
  endif()
endif()

# How much of the environment a stored library has to have been built with
# before it may be reused.
#
# Two different things are mixed together in what decides a build. What the
# library *is* -- which library, which version, which sources, which features,
# which options -- is identity, and a difference there is a different library
# whatever the mode. The rest is the machine it was built on, and how much of
# that has to match is a judgement rather than a fact.
#
#   EXACT       everything, down to the exact flags
#   COMPATIBLE  what decides whether two objects can be linked and behave:
#               the compiler and its major version, the target, the sysroot,
#               the toolchain file, position independence, the build type
#   LOOSE       only what makes the objects usable at all: the target and
#               which compiler it was
#
# In every mode the whole environment is recorded and compared, and anything
# that differs is said out loud. A reuse that is not exact is a decision, and
# a decision that nobody is told about is a surprise later.
# Whether an entry has to be usable somewhere else.
#
# An entry points at the headers that were already in a library's source tree
# rather than copying them, which is cheap and true where it was built. A
# store that travels -- to another machine, into a container, between two CI
# jobs -- needs those headers inside it, and pays for them in disk.
# On, because an entry that points outside itself is not an entry.
#
# It was off: an entry named the include directory in the source cache and
# was true on the machine that wrote it. Which is cheap, and which fails the
# moment anything moves -- another machine, another CI job, a source cache
# that was cleaned -- and fails as a miss, so the library is built again and
# a fresh copy of the same pointing entry is written beside the old one.
#
# The cost is disk, and disk is the cheap side of that trade.
set(CME_STORE_PORTABLE ON CACHE BOOL
  "Copy every header an entry needs into it, so the entry can be used \
somewhere the sources are not")

# How closely a stored library has to match the build asking for it.
#
#   EXACT       everything recorded, spelled the way it was spelled. Two
#               builds that differ by a space in a flag are two libraries.
#   COMPATIBLE  the machine, the compiler and what the flags do to an
#               object. This is the default and it is the honest one: -O2
#               and -O3 are not the same library, and neither are -flto and
#               not, so changing them builds again.
#   LOOSE       the machine and the compiler, and nothing about flags. For
#               a build that knows its flags do not matter -- warnings,
#               include paths, a define that only reaches its own sources --
#               and would rather not rebuild the world to find out.
#
# Set it with -DCME_STORE_MATCH= or in the environment, which is where a CI
# job that wants one answer for every step of it can put it once.
set(cme_store_match "COMPATIBLE")
if(DEFINED ENV{CME_STORE_MATCH} AND NOT "$ENV{CME_STORE_MATCH}" STREQUAL "")
  set(cme_store_match "$ENV{CME_STORE_MATCH}")
endif()
set(CME_STORE_MATCH "${cme_store_match}" CACHE STRING
  "How closely a stored library has to match: EXACT, COMPATIBLE or LOOSE")
set_property(CACHE CME_STORE_MATCH PROPERTY STRINGS EXACT COMPATIBLE LOOSE)
if(NOT CME_STORE_MATCH MATCHES "^(EXACT|COMPATIBLE|LOOSE)$")
  message(FATAL_ERROR
    "cmake-everywhere: CME_STORE_MATCH is ${CME_STORE_MATCH}, and what it "
    "can be is EXACT, COMPATIBLE or LOOSE.")
endif()

# Flags that do not change the object.
#
# A library compiled with -Wall and one compiled without are the same
# library: warnings are what the compiler says, not what it emits. So are
# the flags that decide where the dependency file goes, and how diagnostics
# are coloured.
#
# Everything else counts. That is the deliberate direction of the mistake:
# this cannot know what every optimisation flag implies -- the table is
# hundreds of entries per compiler and it changes with each release, and a
# claim that two sets of flags produce the same object is a claim this has
# no way to check. So flags it does not recognise as harmless are treated as
# significant, and the cost of being wrong is a rebuild rather than a
# library that is not what the build asked for.
set(CME_FLAGS_WITHOUT_EFFECT
    "^-W" "^-w$" "^-pedantic" "^-M[MGPD]?$" "^-M[FTQ]$" "^-fdiagnostics"
    "^-f(no-)?color-diagnostics$" "^-fmessage-length" "^-fno-caret"
    "^--?verbose$" "^-v$" "^-fno-diagnostics" "^-Rpass" "^-fansi-escape")

# Everything about this build that a compiled library could depend on, as
# name and value, so that a difference can be named rather than counted.
# The code that decides what a build contains, as one number.
#
# Everything else in the environment is about the machine and the toolchain,
# and none of it changes when this repository does. So a fix to an importer
# -- one that put objects into an archive they had been missing from -- left
# the name of the result exactly as it was, and the store answered a build
# that had just been fixed with the library from before the fix. The same
# undefined symbols came back, out of a path with `store` in it.
#
# What a port says is already part of the name it is kept under. What reads
# the port is this.
function(cme_recipe_digest out)
  get_property(digest GLOBAL PROPERTY CME_RECIPE_DIGEST)
  if(NOT digest)
    file(GLOB files "${CME_DIR}/cmake-everywhere.cmake"
                    "${CME_DIR}/cmake/*.cmake" "${CME_DIR}/cmake/*.py")
    list(SORT files)
    set(text "")
    foreach(file IN LISTS files)
      file(SHA256 "${file}" one)
      string(APPEND text "${one}")
    endforeach()
    string(SHA256 digest "${text}")
    string(SUBSTRING "${digest}" 0 16 digest)
    set_property(GLOBAL PROPERTY CME_RECIPE_DIGEST "${digest}")
  endif()
  set(${out} "${digest}" PARENT_SCOPE)
endfunction()

function(cme_environment_pairs out)
  set(pairs "")
  foreach(name IN ITEMS
      CMAKE_SYSTEM_NAME CMAKE_SYSTEM_PROCESSOR
      CMAKE_C_COMPILER_ID CMAKE_C_COMPILER_VERSION CMAKE_C_COMPILER
      CMAKE_CXX_COMPILER_ID CMAKE_CXX_COMPILER_VERSION CMAKE_CXX_COMPILER
      CMAKE_CXX_COMPILER_TARGET CMAKE_C_COMPILER_TARGET
      CMAKE_BUILD_TYPE CMAKE_C_FLAGS CMAKE_CXX_FLAGS
      CMAKE_C_FLAGS_RELEASE CMAKE_CXX_FLAGS_RELEASE
      CMAKE_SYSROOT CMAKE_POSITION_INDEPENDENT_CODE
      CMAKE_INTERPROCEDURAL_OPTIMIZATION BUILD_SHARED_LIBS
      CMAKE_CXX_STANDARD CMAKE_OSX_DEPLOYMENT_TARGET CMAKE_OSX_ARCHITECTURES)
    list(APPEND pairs "${name}=${${name}}")
  endforeach()
  # A toolchain file decides most of the above and can decide more, so it
  # counts as a whole rather than by what it happens to set.
  set(toolchain "")
  if(CMAKE_TOOLCHAIN_FILE AND EXISTS "${CMAKE_TOOLCHAIN_FILE}")
    file(SHA256 "${CMAKE_TOOLCHAIN_FILE}" toolchain)
  endif()
  list(APPEND pairs "TOOLCHAIN=${toolchain}")
  cme_recipe_digest(recipe)
  list(APPEND pairs "CME=${recipe}")
  set(${out} "${pairs}" PARENT_SCOPE)
endfunction()

# What an optimisation level already turns on, asked of the compiler.
#
# "-O3 -ftree-vectorize" and "-O3" are the same build if that level already
# vectorises, and telling them apart costs a rebuild of everything for a
# flag that changed nothing. Whether they are the same is not something to
# have an opinion about: GCC will say, flag by flag --
#
#   gcc -Q --help=optimizers -O3
#     -ftree-vectorize                    [enabled]
#     -funroll-loops                      [disabled]
#
# -- and the answer belongs to that compiler at that version, which is the
# only place it is true.
#
# Clang has no such list to print and its documentation does not have one
# either: its levels are pipelines of passes rather than sets of switches.
# It will answer a different question instead, in cme_flag_says_nothing
# below.
function(cme_optimisation_defaults out compiler level)
  string(MAKE_C_IDENTIFIER "${compiler}${level}" cme_slot)
  if(DEFINED CME_OPTIMISATIONS_${cme_slot})
    set(${out} "${CME_OPTIMISATIONS_${cme_slot}}" PARENT_SCOPE)
    return()
  endif()
  set(cme_said "")
  if(compiler AND level)
    execute_process(COMMAND "${compiler}" -Q --help=optimizers "${level}"
                    OUTPUT_VARIABLE cme_text ERROR_QUIET
                    RESULT_VARIABLE cme_code)
    if(cme_code EQUAL 0)
      string(REPLACE "\n" ";" cme_lines "${cme_text}")
      foreach(cme_line IN LISTS cme_lines)
        if(cme_line MATCHES "^ +-f([A-Za-z0-9-]+) +\\[(enabled|disabled)\\]")
          list(APPEND cme_said "${CMAKE_MATCH_1}=${CMAKE_MATCH_2}")
        endif()
      endforeach()
    endif()
  endif()
  set(CME_OPTIMISATIONS_${cme_slot} "${cme_said}" CACHE INTERNAL
      "What ${compiler} says ${level} turns on")
  set(${out} "${cme_said}" PARENT_SCOPE)
endfunction()

# What the compiler proper is asked to do, as one line to compare with
# another.
#
# The driver decides what an optimisation level means and hands the result
# to the compiler proper, and -### prints exactly that:
#
#   clang -### -O2 -x c -c /dev/null      "-cc1" ... "-vectorize-loops" ...
#
# This is the whole of the compilation. Two invocations whose cc1 line is
# the same character for character compile the same object, whatever they
# were spelled as on the outside. Clang has no list of what a level turns on
# to print and its documentation does not have one either, and this is the
# question it will answer instead.
function(cme_driver_line out compiler language words)
  string(MAKE_C_IDENTIFIER "${compiler}${language}${words}" cme_slot)
  if(DEFINED CME_DRIVER_LINE_${cme_slot})
    set(${out} "${CME_DRIVER_LINE_${cme_slot}}" PARENT_SCOPE)
    return()
  endif()
  # An empty translation unit, compiled to nothing: -### runs no command, so
  # this asks what would be run and nothing is written anywhere.
  # "-###" in quotes: a # outside them starts a comment, even in the middle
  # of a word, and the compiler was being run with a lone - and no arguments
  # -- which it reads as a program on standard input.
  execute_process(COMMAND "${compiler}" "-###" -x "${language}" -c /dev/null
                          -o /dev/null ${words}
                  OUTPUT_QUIET ERROR_VARIABLE cme_text
                  RESULT_VARIABLE cme_code)
  set(cme_said "")
  if(cme_code EQUAL 0)
    string(REPLACE "\n" ";" cme_lines "${cme_text}")
    foreach(cme_line IN LISTS cme_lines)
      if(cme_line MATCHES "\"-cc1\"")
        string(APPEND cme_said "${cme_line}")
      endif()
    endforeach()
  endif()
  set(CME_DRIVER_LINE_${cme_slot} "${cme_said}" CACHE INTERNAL
      "What ${compiler} runs for ${language} ${words}")
  set(${out} "${cme_said}" PARENT_SCOPE)
endfunction()

# What a set of flags does to an object, as a string two builds can compare.
#
# Three things are true of flags and none of them is obvious from the text:
# their order mostly does not matter, the same flag twice is the same as
# once, and within a family the last one wins -- -O1 -O2 is -O2, and
# -fomit-frame-pointer -fno-omit-frame-pointer is the second one. A build
# that spells the same thing differently should not rebuild the world, and a
# build that spells a different thing should.
#
# So: what is known not to reach the object is dropped, the families are
# collapsed to their last member, and what is left is sorted. What this does
# not do is claim that two different flags mean the same thing. -O2 and -O3
# are different here, as they are in the object.
function(cme_significant_flags out text)
  separate_arguments(cme_words UNIX_COMMAND "${text}")
  set(cme_optimisation "")
  set(cme_families "")
  set(cme_chosen "")
  set(cme_rest "")
  # A flag whose value is the next word is one word here: sorted apart, an
  # include directory and a macro could change places between two builds
  # that are not the same build.
  set(cme_takes_a_word -isystem -include -imacros -idirafter -iquote -I -D
                       -U -Xclang -Xlinker -mllvm -B -L -l -T -u -z
                       --sysroot -target)
  # The ones that are written both ways: -DFOO and -D FOO are the same
  # define, so they are the same word here.
  set(cme_takes_a_word_closed -I -D -U -L -l)
  set(cme_takes_a_word_and_says_nothing -MF -MT -MQ -o)
  set(cme_glue "")
  foreach(cme_word IN LISTS cme_words)
    if(cme_glue STREQUAL "drop")
      set(cme_glue "")
      continue()
    endif()
    if(cme_glue)
      if(cme_glue IN_LIST cme_takes_a_word_closed)
        list(APPEND cme_rest "${cme_glue}${cme_word}")
      else()
        list(APPEND cme_rest "${cme_glue} ${cme_word}")
      endif()
      set(cme_glue "")
      continue()
    endif()
    if(cme_word IN_LIST cme_takes_a_word_and_says_nothing)
      set(cme_glue "drop")
      continue()
    endif()
    if(cme_word IN_LIST cme_takes_a_word)
      set(cme_glue "${cme_word}")
      continue()
    endif()
    set(cme_drop FALSE)
    foreach(cme_pattern IN LISTS CME_FLAGS_WITHOUT_EFFECT)
      if(cme_word MATCHES "${cme_pattern}")
        set(cme_drop TRUE)
        break()
      endif()
    endforeach()
    if(cme_drop)
      continue()
    endif()
    # The optimisation level, of which there is one: the last.
    if(cme_word MATCHES "^-O[0-9szg]?$" OR cme_word STREQUAL "-Ofast")
      if(cme_word STREQUAL "-O")
        set(cme_word "-O1")
      endif()
      set(cme_optimisation "${cme_word}")
      continue()
    endif()
    # A switch and the switch that turns it off are one family; so are the
    # settings written -fname=value.
    if(cme_word MATCHES "^-(f|m)(no-)?([^=]+)(=.*)?$")
      set(cme_family "${CMAKE_MATCH_1}${CMAKE_MATCH_3}")
      list(FIND cme_families "${cme_family}" cme_at)
      if(cme_at EQUAL -1)
        list(APPEND cme_families "${cme_family}")
        list(APPEND cme_chosen "${cme_word}")
      else()
        list(REMOVE_AT cme_chosen ${cme_at})
        list(INSERT cme_chosen ${cme_at} "${cme_word}")
      endif()
      continue()
    endif()
    list(APPEND cme_rest "${cme_word}")
  endforeach()
  # What the level already says, dropped -- after the families have been
  # collapsed and not before. Before, a flag the level sets could be dropped
  # while the flag it overrode stayed: "-O3 -fno-tree-vectorize
  # -ftree-vectorize" would keep the -fno- and name a build that vectorises
  # as one that does not, and a build that really had vectorising off would
  # then answer to that name too.
  set(cme_kept "")
  foreach(cme_word IN LISTS cme_chosen)
    set(cme_nothing FALSE)
    if(CME_OPTIMISATION_DEFAULTS AND cme_word MATCHES "^-f(no-)?([A-Za-z0-9-]+)$")
      set(cme_negated "${CMAKE_MATCH_1}")
      set(cme_switch "${CMAKE_MATCH_2}")
      set(cme_wanted "enabled")
      if(cme_negated)
        set(cme_wanted "disabled")
      endif()
      if("${cme_switch}=${cme_wanted}" IN_LIST CME_OPTIMISATION_DEFAULTS)
        set(cme_nothing TRUE)
      endif()
    endif()
    if(NOT cme_nothing)
      list(APPEND cme_kept "${cme_word}")
    endif()
  endforeach()

  # And the other way of asking, for the compiler that has no list: take the
  # flag out of this build's own command line and see whether the compiler
  # proper is told anything different. Not "level against level plus flag",
  # because what a level means depends on the rest of it -- the target, the
  # sysroot, the architecture -- and a flag that says nothing on this machine
  # can say something for the machine being built for.
  #
  # A flag that is dropped leaves the command line before the next one is
  # asked about, so two flags cannot each be dropped because the other one
  # was there.
  if(CME_OPTIMISATION_DRIVER)
    # In the language the flags are for. Asked as C, a C++ build's -fno-rtti
    # is a flag the compiler has no use for and drops, and two libraries that
    # differ by whether they have run-time type information would have been
    # given one name.
    set(cme_language "c")
    if(CME_OPTIMISATION_LANGUAGE)
      set(cme_language "${CME_OPTIMISATION_LANGUAGE}")
    endif()
    set(cme_context ${CME_OPTIMISATION_LEVEL} ${CME_OPTIMISATION_DRIVER_ARGS}
                    ${cme_kept})
    set(cme_survived "")
    foreach(cme_word IN LISTS cme_kept)
      set(cme_without ${cme_context})
      list(REMOVE_ITEM cme_without "${cme_word}")
      cme_driver_line(cme_full "${CME_OPTIMISATION_DRIVER}"
                      "${cme_language}" "${cme_context}")
      cme_driver_line(cme_less "${CME_OPTIMISATION_DRIVER}"
                      "${cme_language}" "${cme_without}")
      if(cme_full AND cme_less AND cme_full STREQUAL cme_less)
        set(cme_context ${cme_without})
      else()
        list(APPEND cme_survived "${cme_word}")
      endif()
    endforeach()
    set(cme_kept ${cme_survived})
  endif()
  list(APPEND cme_rest ${cme_kept})
  if(cme_optimisation)
    list(APPEND cme_rest "${cme_optimisation}")
  endif()
  list(SORT cme_rest)
  list(JOIN cme_rest " " cme_said)
  set(${out} "${cme_said}" PARENT_SCOPE)
endfunction()

# What the machine being built for can do, read from the flags this build
# compiles with rather than worked out again by every port.
#
# On most systems these questions have one answer: a Linux has threads.
# WebAssembly is where they do not -- a wasm build has threads when it is
# compiled with -pthread, which is workers and shared memory, and has none
# when it is not, and the same sources have to build both ways. A port that
# assumes one gets a library that will not link into the other, and a port
# that guesses gets it wrong for somebody.
#
# So the answer is worked out once, from what this build actually compiles
# with, and every port can branch on it:
#
#   if(CME_MACHINE_THREADS) ... else() ... endif()
#
# Asked for the first time when the first port is declared, because that is
# after the project has set its flags: read while cmake-everywhere is being
# included, this would see the flags of a build that has not decided yet.
function(cme_machine_capabilities)
  if(DEFINED CME_MACHINE_THREADS)
    return()
  endif()
  set(cme_text "${CMAKE_C_FLAGS} ${CMAKE_CXX_FLAGS}")
  foreach(cme_config IN ITEMS DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
    string(APPEND cme_text
           " ${CMAKE_C_FLAGS_${cme_config}} ${CMAKE_CXX_FLAGS_${cme_config}}")
  endforeach()
  separate_arguments(cme_words UNIX_COMMAND "${cme_text}")
  # Everywhere else they are there, and a port that asks is asking about the
  # machine and not about the flags.
  set(cme_threads TRUE)
  set(cme_simd FALSE)
  if(CMAKE_SYSTEM_NAME STREQUAL "Emscripten")
    set(cme_threads FALSE)
    foreach(cme_word IN LISTS cme_words)
      # The three spellings of the same thing: the flag, the setting it is
      # short for, and the instructions it needs.
      if(cme_word STREQUAL "-pthread" OR cme_word STREQUAL "-matomics"
         OR cme_word MATCHES "^-s?USE_PTHREADS=1$")
        set(cme_threads TRUE)
      endif()
      if(cme_word STREQUAL "-msimd128")
        set(cme_simd TRUE)
      endif()
    endforeach()
  endif()
  set(CME_MACHINE_THREADS "${cme_threads}" CACHE INTERNAL
      "Whether what is being built for has threads")
  set(CME_MACHINE_SIMD "${cme_simd}" CACHE INTERNAL
      "Whether what is being built for has the SIMD instructions")
endfunction()

# The flags this build compiles with, both kinds of them: the ones that
# apply always and the ones the build type adds.
function(cme_flags_of out language)
  set(cme_text "${CMAKE_${language}_FLAGS}")
  if(CMAKE_BUILD_TYPE)
    string(TOUPPER "${CMAKE_BUILD_TYPE}" cme_config)
    string(APPEND cme_text " ${CMAKE_${language}_FLAGS_${cme_config}}")
  endif()
  # Which level these flags end up at, so the compiler can be asked what it
  # already turns on there.
  set(cme_level "")
  separate_arguments(cme_words UNIX_COMMAND "${cme_text}")
  foreach(cme_word IN LISTS cme_words)
    if(cme_word MATCHES "^-O[0-9szg]?$" OR cme_word STREQUAL "-Ofast")
      set(cme_level "${cme_word}")
    endif()
  endforeach()
  cme_optimisation_defaults(CME_OPTIMISATION_DEFAULTS
                            "${CMAKE_${language}_COMPILER}" "${cme_level}")
  # The compiler that has no list to print is asked one flag at a time
  # instead, by what its driver hands to the compiler proper.
  set(CME_OPTIMISATION_DRIVER "")
  set(CME_OPTIMISATION_LEVEL "${cme_level}")
  set(CME_OPTIMISATION_DRIVER_ARGS "")
  set(CME_OPTIMISATION_LANGUAGE "c")
  if(language STREQUAL "CXX")
    set(CME_OPTIMISATION_LANGUAGE "c++")
  endif()
  if(NOT CME_OPTIMISATION_DEFAULTS
     AND CMAKE_${language}_COMPILER_ID MATCHES "Clang")
    set(CME_OPTIMISATION_DRIVER "${CMAKE_${language}_COMPILER}")
    # What the flags are for. One clang builds for every target it knows, and
    # its defaults are the target's: frame pointers are kept on some and
    # dropped on others, so asking without the target answers about the
    # wrong machine.
    if(CMAKE_${language}_COMPILER_TARGET)
      list(APPEND CME_OPTIMISATION_DRIVER_ARGS
           "--target=${CMAKE_${language}_COMPILER_TARGET}")
    endif()
    if(CMAKE_SYSROOT)
      list(APPEND CME_OPTIMISATION_DRIVER_ARGS "--sysroot=${CMAKE_SYSROOT}")
    endif()
  endif()
  cme_significant_flags(cme_said "${cme_text}")
  set(${out} "${cme_said}" PARENT_SCOPE)
endfunction()

# The compiler's major version. A patch release of the same compiler does not
# make a library it built unusable, and treating it as though it did means
# rebuilding everything on a Tuesday.
function(cme_major out version)
  string(REGEX REPLACE "^([0-9]+).*$" "\\1" major "${version}")
  set(${out} "${major}" PARENT_SCOPE)
endfunction()

# The part of the environment the name is made from, which is the part that
# has to match.
function(cme_environment_key out)
  if(CME_STORE_MATCH STREQUAL "EXACT")
    cme_environment_pairs(pairs)
    list(JOIN pairs "|" text)
    set(${out} "${text}" PARENT_SCOPE)
    return()
  endif()

  cme_major(c_major "${CMAKE_C_COMPILER_VERSION}")
  cme_major(cxx_major "${CMAKE_CXX_COMPILER_VERSION}")
  cme_flags_of(c_flags C)
  cme_flags_of(cxx_flags CXX)
  set(toolchain "")
  if(CMAKE_TOOLCHAIN_FILE AND EXISTS "${CMAKE_TOOLCHAIN_FILE}")
    file(SHA256 "${CMAKE_TOOLCHAIN_FILE}" toolchain)
  endif()

  if(CME_STORE_MATCH STREQUAL "LOOSE")
    set(parts "${CMAKE_SYSTEM_NAME}" "${CMAKE_SYSTEM_PROCESSOR}"
              "${CMAKE_C_COMPILER_ID}" "${CMAKE_CXX_COMPILER_ID}"
              "${CMAKE_CXX_COMPILER_TARGET}" "${CMAKE_SYSROOT}"
              "${CMAKE_INTERPROCEDURAL_OPTIMIZATION}" "${BUILD_SHARED_LIBS}"
              "${toolchain}")
  else()
    set(parts "${CMAKE_SYSTEM_NAME}" "${CMAKE_SYSTEM_PROCESSOR}"
              "${CMAKE_C_COMPILER_ID}" "${c_major}"
              "${CMAKE_CXX_COMPILER_ID}" "${cxx_major}"
              "${CMAKE_CXX_COMPILER_TARGET}" "${CMAKE_C_COMPILER_TARGET}"
              "${CMAKE_SYSROOT}" "${CMAKE_POSITION_INDEPENDENT_CODE}"
              # Objects compiled for link-time optimisation are not the same
              # objects, and a library built one way is not the library built
              # the other -- whatever else matches.
              #
              # CMAKE_INTERPROCEDURAL_OPTIMIZATION is how that is asked of
              # CMake, and it is not the only way it is asked: a build that
              # puts -flto in its own flags gets objects that are bitcode
              # just the same. So the flags are part of the name as well.
              # They decide what an object is, which is the question this
              # name answers.
              "${CMAKE_INTERPROCEDURAL_OPTIMIZATION}" "${BUILD_SHARED_LIBS}"
              "${c_flags}" "${cxx_flags}"
              "${CMAKE_CXX_STANDARD}" "${CMAKE_BUILD_TYPE}"
              "${CMAKE_OSX_DEPLOYMENT_TARGET}" "${CMAKE_OSX_ARCHITECTURES}"
              "${toolchain}")
  endif()
  # In every mode, including the loosest: this is not something about the
  # machine that a build can be forgiving about.
  cme_recipe_digest(recipe)
  list(APPEND parts "${recipe}")
  list(JOIN parts "|" text)
  set(${out} "${CME_STORE_MATCH}|${text}" PARENT_SCOPE)
endfunction()

# What was recorded when this was built against what is true now. Everything
# that differs is named; whether any of it matters was decided by the mode
# when the name was made.
function(cme_store_differences entry)
  if(NOT EXISTS "${entry}/environment.txt")
    return()
  endif()
  file(STRINGS "${entry}/environment.txt" recorded)
  cme_environment_pairs(now)
  set(differences "")
  foreach(pair IN LISTS recorded)
    if(NOT pair MATCHES "^([^=]+)=(.*)$")
      continue()
    endif()
    set(name "${CMAKE_MATCH_1}")
    set(was "${CMAKE_MATCH_2}")
    foreach(current IN LISTS now)
      if(current MATCHES "^${name}=(.*)$")
        if(NOT "${CMAKE_MATCH_1}" STREQUAL "${was}")
          list(APPEND differences "${name}: built with [${was}], now [${CMAKE_MATCH_1}]")
        endif()
        break()
      endif()
    endforeach()
  endforeach()
  if(differences)
    list(LENGTH differences count)
    message(STATUS
      "cmake-everywhere: reusing it across ${count} difference(s), because "
      "CME_STORE_MATCH is ${CME_STORE_MATCH}")
    foreach(difference IN LISTS differences)
      message(STATUS "    ${difference}")
    endforeach()
  endif()
endfunction()

# What the library is, as opposed to what it was built on. A difference here
# is a different library in any mode.
function(cme_identity_key out port version)
  cme_enabled_features(${port} features)
  cme_port_field(options ${port} OPTIONS)
  foreach(feature IN LISTS features)
    cme_feature_field(extra ${port} ${feature} OPTIONS)
    list(APPEND options ${extra})
    cme_feature_field(extra ${port} ${feature} GN_ARGS)
    list(APPEND options ${extra})
  endforeach()
  cme_port_field(gn_args ${port} GN_ARGS)
  list(APPEND options ${gn_args} ${CME_OPTIONS_${port}} ${CME_GN_ARGS_${port}})

  # The port file itself: changing what a port does has to change the name of
  # what it produces.
  set(recipe "")
  get_property(port_dirs GLOBAL PROPERTY CME_PORT_${port}_DIRS)
  foreach(port_dir IN LISTS port_dirs)
    file(GLOB files "${port_dir}/*.cmake" "${port_dir}/patches/*")
    foreach(file IN LISTS files)
      file(SHA256 "${file}" digest)
      string(APPEND recipe "${digest}")
    endforeach()
  endforeach()
  if(NOT port_dirs)
    # A port a project declared in its own CMakeLists has no file of its own,
    # so what it said is hashed instead. Either way, changing what a port
    # does changes the name of what it produces.
    get_property(recipe GLOBAL PROPERTY CME_PORT_${port}_RECIPE)
  endif()

  # And everything underneath, by the same rule and in full. A version and a
  # feature list is not enough: editing zlib's port changes what zlib is, and
  # everything built against it is something else too.
  set(beneath "")
  cme_gn_dependency_ports_or_depends(${port} deps)
  foreach(dep IN LISTS deps)
    cme_effective_version(${dep} dep_version)
    cme_identity_key(dep_identity ${dep} "${dep_version}")
    list(APPEND beneath "${dep_identity}")
  endforeach()

  list(JOIN options "|" options)
  list(JOIN features "," features)
  list(JOIN beneath "|" beneath)
  set(${out} "${port}|${version}|${features}|${options}|${recipe}|${beneath}"
      PARENT_SCOPE)
endfunction()

# Dependencies of a port, including the ones a feature brought. Named apart
# from the one in gn.cmake because this is asked before a port is known to be
# a GN project at all.
function(cme_gn_dependency_ports_or_depends port out)
  cme_port_field(depends ${port} DEPENDS)
  cme_enabled_features(${port} features)
  foreach(feature IN LISTS features)
    cme_feature_field(extra ${port} ${feature} DEPENDS)
    list(APPEND depends ${extra})
  endforeach()
  set(result "")
  foreach(spec IN LISTS depends)
    cme_split_requirement("${spec}" dep unused unused_features)
    list(APPEND result "${dep}")
  endforeach()
  if(result)
    list(REMOVE_DUPLICATES result)
  endif()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

function(cme_store_key out port version)
  cme_identity_key(identity ${port} "${version}")
  cme_environment_key(environment)
  string(SHA256 digest "2|${identity}|${environment}")
  string(SUBSTRING "${digest}" 0 16 digest)
  set(${out} "${digest}" PARENT_SCOPE)
endfunction()

function(cme_store_entry out port version)
  if(NOT CME_STORE)
    set(${out} "" PARENT_SCOPE)
    return()
  endif()
  # A library that cannot be kept, said by the port rather than found out.
  #
  # What is kept is archives, the headers they were compiled against, and the
  # module interface units a consumer imports. A library whose interface units
  # are not self-contained -- googletest's fork compiles its own sources as
  # module units, and they include headers from inside its tree -- is one whose
  # entry cannot be compiled against, and every build that reads it fails in
  # the same obscure way: a header not found under a path that is a hash.
  # `STORE NEVER` is a port saying so once, where the port is.
  cme_port_field(rule ${port} STORE)
  if(rule STREQUAL "NEVER")
    set(${out} "" PARENT_SCOPE)
    return()
  endif()
  cme_store_key(key ${port} "${version}")
  set(${out} "${CME_STORE}/${port}/${version}-${key}" PARENT_SCOPE)
endfunction()

# A build with no network. Everything a build reads has to be in the source
# cache already, put there by a run that did have one -- which is what
# tools/prefetch is for. This is not an optimisation: some builders, flatpak
# among them, take the network away on purpose, and a build that quietly
# reaches for it there does not fail, it hangs and then fails obscurely.
option(CME_OFFLINE "Refuse to fetch anything; use what is in the cache" OFF)
if(CME_OFFLINE)
  # A cache is one way to have the sources already, and not the only one.
  #
  # This used to stop here when no cache was named, which was true while a
  # cache was always named: the provider made one by default. It no longer
  # does, and the builds that have no network are exactly the ones that hand
  # every library over as a directory -- flatpak-builder, Nix and Guix each
  # fetch what a build needs and say where each of them is. Such a build has
  # nowhere to read a cache from and needs none.
  #
  # So having nowhere to read from is not the error. Having to fetch is, and
  # that is said where a port is about to be fetched, naming the port.
  set(FETCHCONTENT_FULLY_DISCONNECTED ON CACHE BOOL "" FORCE)
  if(CPM_SOURCE_CACHE)
    message(STATUS "cmake-everywhere: offline, reading ${CPM_SOURCE_CACHE}")
  else()
    message(STATUS
      "cmake-everywhere: offline; every library has to be a directory this "
      "build was given")
  endif()
endif()

# Fetch and stop. Used by tools/prefetch to fill a cache for a build that
# will have no network, and useless for anything else: nothing is built, so
# nothing can be linked.
option(CME_FETCH_ONLY "Fetch what the ports name and build none of it" OFF)

set(CME_COMPILER_CACHE "AUTO" CACHE STRING
  "A compiler cache for ports: AUTO to use ccache when it is there, OFF, or \
the name of one")
if(CME_COMPILER_CACHE STREQUAL "AUTO")
  find_program(CME_CCACHE NAMES ccache sccache)
  if(CME_CCACHE)
    set(CME_COMPILER_CACHE "${CME_CCACHE}" CACHE STRING "" FORCE)
    message(STATUS "cmake-everywhere: ports are compiled through ${CME_CCACHE}")
  else()
    set(CME_COMPILER_CACHE "OFF" CACHE STRING "" FORCE)
  endif()
endif()

# FindBoost is gone, and this answers for Boost.
#
# CMake 3.30 removed FindBoost and warns at every find_package(Boost) until
# the policy is set. Every one of those calls is answered here, by ports,
# and never by FindBoost -- so the warning is about something that cannot
# happen, printed once per call, in a build that may make a hundred of them.
# It is set here rather than left for the project to set, because the project
# is not the one who decided FindBoost would not be used.
if(POLICY CMP0167)
  cmake_policy(SET CMP0167 NEW)
  set(CMAKE_POLICY_DEFAULT_CMP0167 NEW)
endif()

# And the same for a policy warning a port cannot fix. install() DESTINATION
# paths are normalised under CMP0177, and a released library whose
# cmake_minimum_required predates it warns for every install rule it has --
# rules this never runs, because a dependency's install rules are not the
# consumer's. The trees are not ours to correct, so they are configured with
# the answer rather than the question.
if(POLICY CMP0177)
  set(CMAKE_POLICY_DEFAULT_CMP0177 NEW)
endif()

# Every project() call in this configuration reads what the tree it is in
# carries, before its own first line. See cmake/source-ports.cmake.
list(APPEND CMAKE_PROJECT_INCLUDE_BEFORE "${CME_DIR}/cmake/source-ports.cmake")

# CPM, which has to be asked twice where a build directory has seen another
# copy of it.
#
# It writes the directory it was first included from into the cache, and an
# include from anywhere else warns about versions and returns -- without
# defining CPMAddPackage, which is the one command this needs. A build
# directory configured once against a project that carried its own CPM keeps
# that path for ever, so the second configure, after that project had stopped
# carrying one, failed on a command that had been there a moment before. What
# is wanted is the copy beside this file, so where the guard has swallowed it
# the guard is put aside and the file is read again.
include("${CME_DIR}/cmake/CPM.cmake")
if(NOT COMMAND CPMAddPackage)
  set(CPM_DIRECTORY "" CACHE INTERNAL "" FORCE)
  set_property(GLOBAL PROPERTY CPM_INITIALIZED)
  include("${CME_DIR}/cmake/CPM.cmake")
  if(NOT COMMAND CPMAddPackage)
    message(FATAL_ERROR
      "cmake-everywhere: the copy of CPM beside this file defined nothing. "
      "Delete CMakeCache.txt and configure again; if that does not help, "
      "this is a bug here and not in your build.")
  endif()
endif()
include("${CME_DIR}/cmake/gn.cmake")
include("${CME_DIR}/cmake/cmakeproject.cmake")
include("${CME_DIR}/cmake/mesonproject.cmake")
include("${CME_DIR}/cmake/configureproject.cmake")
include("${CME_DIR}/cmake/cargoproject.cmake")
include("${CME_DIR}/cmake/ninjaproject.cmake")
include("${CME_DIR}/cmake/store-copy.cmake")

set(CME_REGISTRY "${CME_DIR}/registry" CACHE PATH
  "The ports that come with this. Overlays are searched before it.")

# Ports do not have to be ours, and that is the point.
#
# What makes CPM worth using is not that it is CMake and convenient. It is
# that a library needs nobody's permission: a git URL and a tag are enough,
# the repository already exists, and a project can depend on it this
# afternoon without an index accepting it first. A registry that only worked
# for what it contained would take exactly that away and hand it back as a
# queue.
#
# So there are three places a port comes from, searched in this order:
#
#   the project    -- cme_declare_port() written in your own CMakeLists,
#                     for a library nobody has ported and nobody needs to
#   an overlay     -- a directory of ports, or the URL of a repository of
#                     them, which anyone can publish and anyone can name
#   the registry   -- the ones that come with this
#
# The first one that names a port wins, so an overlay can correct a port
# here without waiting for us, and a project can correct an overlay without
# waiting for it. Nothing has to be merged anywhere for any of it to work.
set(CME_OVERLAYS "" CACHE STRING
  "Directories of ports, or URLs of repositories of them, searched before \
the bundled registry. A URL may end in #ref to pin it to a branch or tag.")
if(DEFINED ENV{XDG_CACHE_HOME})
  set(cme_overlay_default "$ENV{XDG_CACHE_HOME}/cmake-everywhere/overlays")
else()
  set(cme_overlay_default "$ENV{HOME}/.cache/cmake-everywhere/overlays")
endif()
set(CME_OVERLAY_CACHE "${cme_overlay_default}" CACHE PATH
  "Where overlay repositories are cloned")
# An overlay is cloned once and then left alone. A dependency tree that
# quietly changes under a project between two configures of the same source
# is worse than one that is out of date, and out of date is one flag away.
# An overlay pinned with #ref is never refreshed at all: it is pinned.
set(CME_OVERLAY_REFRESH OFF CACHE BOOL
  "Update overlays that were named without a ref before reading them")

# A library that needs libraries nobody has ported has to be able to say so
# itself, or every one of its consumers says it instead. Whatever it says is
# read after it is fetched and before it is configured, which is before its
# own find_package calls happen -- so a project names what it uses, and
# nothing underneath that leaks into it.
#
# A library that uses this already says it, in its own CMakeLists, and needs
# no file: those calls run at the right moment on their own. The file is for
# the ones that have never heard of any of this, and it can be put there by
# whoever declares them, with PORTS_FROM.
set(CME_SOURCE_PORTS ON CACHE BOOL
  "Read the port declarations a fetched source carries")

# And then the same declarations, without the fetching.
#
# Knowing what a library needs by cloning the library is backwards when the
# question is whether this machine already has it. So what a project declares
# is installed beside it, and a prefix that has the library has the
# declarations too: share/cmake-everywhere/ports/<name>/port.cmake. No index,
# no server, no clone -- it arrives with the package it describes.
set(CME_SYSTEM_PORTS ON CACHE BOOL
  "Read port declarations installed in the prefixes")
set(CME_EXPORT_PORTS ON CACHE BOOL
  "Install the ports this project declares, beside this project")
set(CME_EXPORT_DESTINATION "share/cmake-everywhere/ports" CACHE STRING
  "Where a port is installed to, under the prefix")

# What this build resolved to, in a file meant to be committed.
#
# A port that came from somewhere else is code this build reads and a library
# it fetches, and both can change under a project without a line of the
# project changing. So both are written down: the commit a library was
# fetched at, the digest of an archive, and the digest of every port file
# read from an overlay, a prefix, a URL or a library's own tree. On the next
# build they have to still be that, or the build stops and says which one
# moved.
#
# Ports the project itself declares are not in it: they are in the project,
# and the project is what the lock is for.
set(CME_LOCK "${CMAKE_SOURCE_DIR}/cme-lock.json" CACHE FILEPATH
  "Where the resolved commits and digests are kept, or empty for none")
set(CME_LOCK_UPDATE OFF CACHE BOOL
  "Take what this build resolved to as the new lock, for everything")
# Updating one library should not re-pin the others.
#
# A blanket update takes whatever every library happens to be today and
# writes all of it down as intended, in one commit, under the heading of
# updating one thing. Anything that moved underneath -- another library's
# tag repointed, a port file edited in an overlay -- is re-pinned in the same
# breath and reviewed as part of somebody else's change. So an update names
# what it is updating, and everything else is still held to what the lock
# says.
set(CME_RELOCK "" CACHE STRING
  "Ports this build may write new facts about; the rest are held to the lock")
# Writing the lock is its own run, because an ordinary build does not fetch
# what it does not need: a library the system has is never downloaded, and
# one that is already in the store is not either. A lock written by such a
# build is a lock with holes in it, and a build that writes one says which
# holes it left.
#
# This makes a run that has to reach everything: nothing from the system,
# nothing from the store, every library fetched and every port read.
set(CME_LOCK_ALL OFF CACHE BOOL
  "Ignore the system and the store, fetch everything, and write the lock")
if(CME_LOCK_ALL)
  set(CME_SYSTEM "NEVER")
  # Reaching everything and re-pinning everything are two decisions. With
  # CME_RELOCK given, this run fetches all of it -- so the lock comes out
  # whole -- and only the named ports may come out different.
  if(NOT CME_RELOCK)
    set(CME_LOCK_UPDATE ON)
  endif()
endif()

set(CME_UNLOCKED "" CACHE STRING
  "Ports that are deliberately not pinned: a branch you are following, or a \
port you are editing")
set(CME_SYSTEM "AUTO" CACHE STRING
  "AUTO: take a package from the system when it is there and new enough. \
ALWAYS: refuse to build anything, the system must have it. \
NEVER: build everything from source.")
set_property(CACHE CME_SYSTEM PROPERTY STRINGS AUTO ALWAYS NEVER)
set(CME_LOCK_FILE "${CMAKE_BINARY_DIR}/cme-report.txt" CACHE FILEPATH
  "Where the report of what this build decided is written")
set(CME_DEFAULT_FEATURES "" CACHE STRING
  "Features to turn on wherever a library has one by that name, and -name to \
refuse one wherever it appears")
set(CME_ACCEPT_LICENSES "" CACHE STRING
  "Licences a library may be under, or empty for no opinion")
# CMake 4 refuses to configure a project whose cmake_minimum_required asks
# for less than 3.5, and a good many released libraries ask for less than
# that: libogg 1.3.5 asks for 3.0. These are trees this registry did not
# write and cannot correct, and the policies a port is built with are the
# ones the port pins anyway, so the floor is raised for them rather than the
# library being unusable. A port that needs a different floor says so.
set(CME_POLICY_VERSION_MINIMUM "3.5" CACHE STRING
  "Policy floor for ported projects whose own cmake_minimum_required is older")

# ---------------------------------------------------------------- the lock

# Both of the things that are finished at the end of a configuration rather
# than while it runs, because both are about the whole of it.
function(cme_finish)
  cme_finish_exports()
  cme_lock_write()
  cme_store_publish()
endfunction()

# The default build's reason to write anything into the store.
#
# Made here, at the top level, because this is the one directory whose
# default build is the build: every port is added with EXCLUDE_FROM_ALL, so
# a target made beside one of them is in nobody's default build however it
# was declared.
function(cme_store_publish)
  get_property(targets GLOBAL PROPERTY CME_STORE_TARGETS)
  if(NOT targets)
    return()
  endif()
  add_custom_target(cme_store ALL)
  add_dependencies(cme_store ${targets})
endfunction()

function(cme_schedule_finish)
  get_property(scheduled GLOBAL PROPERTY CME_FINISH_SCHEDULED)
  if(scheduled)
    return()
  endif()
  set_property(GLOBAL PROPERTY CME_FINISH_SCHEDULED TRUE)
  cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL cme_finish)
endfunction()

# Whether a port is being followed rather than pinned.
#
# The project may say so, on the command line or in the declaration it wrote.
# An overlay it named may say so, because naming the overlay was the
# project's decision too. A library may not say it about itself, and a
# library may not say it about another one: a thing that is being pinned does
# not get to ask not to be. When one tries, it is said out loud rather than
# ignored quietly, and it is pinned anyway.
function(cme_lock_ignored out port)
  if("${port}" IN_LIST CME_UNLOCKED)
    set(${out} TRUE PARENT_SCOPE)
    return()
  endif()
  get_property(said GLOBAL PROPERTY CME_PORT_${port}_UNLOCKED)
  set(${out} "${said}" PARENT_SCOPE)
endfunction()

# Said where a port is declared, or afterwards about one declared in the same
# breath.
#
# The rule is the same for everyone, a project and a library alike: you may
# say it about yourself, and about a port you declared. You may not say it
# about a port somebody else declared -- a library cannot unpin the registry's
# zlib because it happens to use it, and neither can a library it pulled in.
# Anything wider than that is the project's to say on the command line, which
# is where CME_UNLOCKED is.
function(cme_port_unlocked port)
  get_property(origin GLOBAL PROPERTY CME_PORT_ORIGIN)
  if(NOT origin)
    set(origin "the project")
  endif()
  get_property(declared_by GLOBAL PROPERTY CME_PORT_${port}_ORIGIN)
  get_property(speaking_for GLOBAL PROPERTY CME_READING_FOR)
  if(NOT declared_by)
    # Said before the declaration it goes with. Kept, and applied if the same
    # voice does declare it; a file that only asks and never declares has
    # asked about somebody else's port.
    set_property(GLOBAL PROPERTY CME_UNLOCK_ASKED_${port} "${origin}")
    return()
  endif()
  if(NOT declared_by STREQUAL origin AND NOT port STREQUAL speaking_for)
    message(WARNING
      "cmake-everywhere: ${origin} says ${port} should not be pinned, and "
      "${port} was declared by ${declared_by}. A port can be unpinned by "
      "whoever declared it and by the library it is, and by nobody else. "
      "${port} stays pinned; -DCME_UNLOCKED=${port} is this project's to say.")
    return()
  endif()
  set_property(GLOBAL PROPERTY CME_PORT_${port}_UNLOCKED TRUE)
endfunction()

# What a copy that is installed on this machine was built with.
#
# Written into the port that is installed beside a library, by the build that
# installed it. A copy is one version built one way, and the one thing that
# was always guesswork -- whether it has the feature this build needs -- is
# not a guess when the copy says so.
#
# It is honoured only from a port that was read out of a prefix. In a source
# tree the same line is a statement about somebody else's machine.
function(cme_installed_with port)
  cmake_parse_arguments(COPY "" "VERSION;REVISION" "FEATURES;NEEDED" ${ARGN})
  get_property(origin GLOBAL PROPERTY CME_PORT_ORIGIN)
  if(NOT origin MATCHES "^the system")
    return()
  endif()
  set_property(GLOBAL PROPERTY CME_INSTALLED_FEATURES_${port}
               "${COPY_FEATURES}")
  set_property(GLOBAL PROPERTY CME_INSTALLED_SAID_${port} TRUE)
  set_property(GLOBAL PROPERTY CME_INSTALLED_VERSION_${port} "${COPY_VERSION}")
  set_property(GLOBAL PROPERTY CME_INSTALLED_NEEDED_${port} "${COPY_NEEDED}")
  set_property(GLOBAL PROPERTY CME_INSTALLED_REVISION_${port}
               "${COPY_REVISION}")
endfunction()

function(cme_lock_read)
  get_property(done GLOBAL PROPERTY CME_LOCK_READ)
  if(done)
    return()
  endif()
  set_property(GLOBAL PROPERTY CME_LOCK_READ TRUE)
  if(NOT CME_LOCK OR NOT EXISTS "${CME_LOCK}")
    return()
  endif()
  file(READ "${CME_LOCK}" text)
  string(JSON count ERROR_VARIABLE bad LENGTH "${text}" ports)
  if(bad)
    message(FATAL_ERROR
      "cmake-everywhere: cannot read ${CME_LOCK}: ${bad}. It is written by "
      "this and meant to be committed; if it has been damaged, delete it and "
      "configure once with -DCME_LOCK_ALL=ON.")
  endif()
  if(count EQUAL 0)
    return()
  endif()
  math(EXPR last "${count} - 1")
  foreach(index RANGE 0 ${last})
    string(JSON port MEMBER "${text}" ports ${index})
    string(JSON entry GET "${text}" ports "${port}")
    string(JSON kinds LENGTH "${entry}")
    if(kinds EQUAL 0)
      continue()
    endif()
    math(EXPR kind_last "${kinds} - 1")
    foreach(at RANGE 0 ${kind_last})
      string(JSON kind MEMBER "${entry}" ${at})
      string(JSON what TYPE "${entry}" "${kind}")
      if(what STREQUAL "ARRAY")
        string(JSON many LENGTH "${entry}" "${kind}")
        if(many EQUAL 0)
          continue()
        endif()
        math(EXPR many_last "${many} - 1")
        foreach(one RANGE 0 ${many_last})
          string(JSON value GET "${entry}" "${kind}" ${one})
          set_property(GLOBAL APPEND PROPERTY CME_LOCKED
                       "${port} ${kind} ${value}")
        endforeach()
      else()
        string(JSON value GET "${entry}" "${kind}")
        set_property(GLOBAL APPEND PROPERTY CME_LOCKED
                     "${port} ${kind} ${value}")
      endif()
    endforeach()
  endforeach()
endfunction()

# One fact about one port: checked against the lock if the lock has an
# opinion about it, and kept so it can be written back out.
function(cme_lock_fact port kind value)
  if(NOT CME_LOCK OR NOT value)
    return()
  endif()
  cme_lock_ignored(followed "${port}")
  if(followed)
    return()
  endif()
  cme_lock_read()
  set(line "${port} ${kind} ${value}")
  get_property(kept GLOBAL PROPERTY CME_LOCK_KEPT)
  if("${line}" IN_LIST kept)
    return()
  endif()
  set_property(GLOBAL APPEND PROPERTY CME_LOCK_KEPT "${line}")
  get_property(locked GLOBAL PROPERTY CME_LOCKED)
  set(said "")
  foreach(other IN LISTS locked)
    if(other MATCHES "^${port} ${kind} (.+)$")
      list(APPEND said "${CMAKE_MATCH_1}")
    endif()
  endforeach()
  if(NOT said)
    return()
  endif()
  if("${value}" IN_LIST said)
    return()
  endif()
  if(CME_LOCK_UPDATE OR "${port}" IN_LIST CME_RELOCK)
    list(JOIN said " or " expected)
    message(STATUS
      "cmake-everywhere: ${port} ${kind} was ${expected} and is now ${value}")
    return()
  endif()
  list(JOIN said " or " expected)

  # A port file that came with the registry changed because the registry
  # did. The lock says which revision of cmake-everywhere wrote it, so that
  # is a fact rather than a guess, and it is a different thing from a port
  # file somebody edited: every port in the registry changed with it.
  if(kind STREQUAL "port" AND CME_VERSION)
    set(was "")
    foreach(other IN LISTS locked)
      if(other MATCHES "^cmake-everywhere version (.+)$")
        set(was "${CMAKE_MATCH_1}")
      endif()
    endforeach()
    if(was AND NOT was STREQUAL "${CME_VERSION}")
      message(FATAL_ERROR
        "cmake-everywhere: ${CME_LOCK} was written against cmake-everywhere "
        "${was}, and this build takes ${CME_VERSION}. Its ports are not the "
        "same files -- ${port} is the first one this build reached.\n"
        "Configure once with -DCME_LOCK_UPDATE=ON to write down what this "
        "revision says, or with -DCME_RELOCK=${port} for that one port. "
        "Nothing else in the lock changes either way: a library is still "
        "held to the commit it is pinned at.")
    endif()
  endif()

  message(FATAL_ERROR
    "cmake-everywhere: ${CME_LOCK} says ${port} ${kind} is ${expected}, and "
    "this build has ${value}.\n"
    "Something that is not in this project changed under it: a library moved, "
    "an archive was replaced, or a port file was edited somewhere else. If "
    "that was meant, configure once with -DCME_RELOCK=${port}, which writes "
    "down the new answer for ${port} and holds everything else to what the "
    "lock already says. If ${port} is one you are deliberately following "
    "rather than pinning, put it in CME_UNLOCKED.")
endfunction()

# The digest of a port file that came from outside this project, recorded
# against the port it declared.
#
# Written down when something asks for the port, and never for a port nothing
# asks for -- which is the same rule the notes above follow, and for the same
# reason. A machine with a registry declares every port it has at the head of
# every build; a lock that recorded each of them would hold two hundred facts
# about files this project never reads, none of which is ever checked, and all
# of which a reader of the lock has to look past to find the five that matter.
function(cme_lock_port_file port)
  get_property(file GLOBAL PROPERTY CME_PORT_${port}_FILE)
  if(NOT file OR NOT EXISTS "${file}")
    return()
  endif()
  file(SHA256 "${file}" digest)
  cme_lock_fact("${port}" "port" "${digest}")
endfunction()

function(cme_lock_write)
  if(NOT CME_LOCK)
    return()
  endif()
  cme_lock_read()
  # What resolved all of this. A project that pins every library it uses and
  # not the thing that reads the pins has written down everything except the
  # part that decides.
  if(CME_VERSION)
    cme_lock_fact("cmake-everywhere" "version" "${CME_VERSION}")
  endif()
  if(CME_FETCHED_SHA256)
    cme_lock_fact("cmake-everywhere" "archive" "${CME_FETCHED_SHA256}")
  endif()
  get_property(kept GLOBAL PROPERTY CME_LOCK_KEPT)
  get_property(locked GLOBAL PROPERTY CME_LOCKED)
  # What was there stays there unless this build learned something else about
  # the same thing. A build that took half its libraries from the system
  # knows nothing about the other half, and a lock that forgot them would
  # pin less every time it was written.
  set(replaced "")
  foreach(line IN LISTS kept)
    string(REGEX REPLACE "^([^ ]+) .*$" "\\1" port "${line}")
    string(REGEX REPLACE "^([^ ]+ [^ ]+) .*$" "\\1" subject "${line}")
    # A fact only supersedes the one in the lock if this run was allowed to
    # write new facts about that port. For everything else the two are the
    # same anyway -- a difference would have stopped the build -- and saying
    # so here is what keeps an update of one library from rewriting the rest.
    if(CME_LOCK_UPDATE OR port IN_LIST CME_RELOCK)
      list(APPEND replaced "${subject}")
    endif()
  endforeach()
  set(all "${kept}")
  foreach(line IN LISTS locked)
    string(REGEX REPLACE "^([^ ]+) .*$" "\\1" port "${line}")
    string(REGEX REPLACE "^([^ ]+ [^ ]+) .*$" "\\1" subject "${line}")
    cme_lock_ignored(followed "${port}")
    if(followed)
      continue()
    endif()
    # A port file is one of several a port can have, so those are added to
    # rather than replaced.
    if(subject IN_LIST replaced AND NOT line MATCHES "^[^ ]+ port ")
      continue()
    endif()
    # And a digest of a port file this build declared and nothing asked for is
    # dropped rather than carried on. Locks written before this rule hold one
    # for every port of the registry; they are facts about files nothing here
    # reads, and nothing ever checks them, because a port file is only read
    # again where the port is used. A port this build never declared is left
    # alone -- this build knows nothing about it either way.
    get_property(cme_was_declared GLOBAL PROPERTY CME_PORT_${port}_ORIGIN)
    get_property(cme_was_used GLOBAL PROPERTY CME_TOUCHED)
    if(line MATCHES "^[^ ]+ port " AND cme_was_declared AND
       NOT port IN_LIST cme_was_used)
      continue()
    endif()
    list(APPEND all "${line}")
  endforeach()
  if(NOT all)
    return()
  endif()

  # What this build could not say anything about, because it never had to
  # look. Said out loud rather than left as a lock that quietly covers less
  # than it appears to.
  get_property(reached GLOBAL PROPERTY CME_LOCK_REACHED)
  get_property(used GLOBAL PROPERTY CME_TOUCHED)
  set(missing "")
  foreach(port IN LISTS used)
    cme_lock_ignored(followed "${port}")
    if(port IN_LIST reached OR followed)
      continue()
    endif()
    set(covered FALSE)
    foreach(line IN LISTS all)
      if(line MATCHES "^${port} ")
        set(covered TRUE)
      endif()
    endforeach()
    if(NOT covered)
      list(APPEND missing "${port}")
    endif()
  endforeach()
  if(missing AND NOT CME_LOCK_ALL)
    list(REMOVE_DUPLICATES missing)
    list(SORT missing)
    list(JOIN missing ", " unsaid)
    message(WARNING
      "cmake-everywhere: the lock does not cover ${unsaid}. This build never "
      "fetched them -- the system or the store answered instead -- so there "
      "is nothing it can honestly write down about them. Configure once with "
      "-DCME_LOCK_ALL=ON, which ignores both and reaches everything, to write "
      "a lock that covers the whole build.")
  endif()
  list(REMOVE_DUPLICATES all)
  list(SORT all)

  # Written as JSON, sorted, one object per port: a lock is read by people
  # reviewing a change to it and by whatever a project already has for
  # reading files, and neither of those should have to learn a format that
  # exists only here.
  set(ports "")
  foreach(line IN LISTS all)
    string(REGEX REPLACE "^([^ ]+) .*$" "\\1" port "${line}")
    list(APPEND ports "${port}")
  endforeach()
  list(REMOVE_DUPLICATES ports)
  list(SORT ports)
  set(objects "")
  foreach(port IN LISTS ports)
    set(kinds "")
    foreach(line IN LISTS all)
      if(line MATCHES "^${port} ([^ ]+) ")
        list(APPEND kinds "${CMAKE_MATCH_1}")
      endif()
    endforeach()
    list(REMOVE_DUPLICATES kinds)
    list(SORT kinds)
    set(fields "")
    foreach(kind IN LISTS kinds)
      set(values "")
      foreach(line IN LISTS all)
        if(line MATCHES "^${port} ${kind} (.+)$")
          list(APPEND values "${CMAKE_MATCH_1}")
        endif()
      endforeach()
      # A kind that can have several values is always an array, whether it
      # has one this time or four. Something reading this should not have to
      # ask what shape a field turned out to be.
      list(LENGTH values many)
      if(kind STREQUAL "port" OR many GREATER 1)
        set(quoted "")
        foreach(value IN LISTS values)
          list(APPEND quoted "        \"${value}\"")
        endforeach()
        list(JOIN quoted ",\n" listed)
        list(APPEND fields "      \"${kind}\": [\n${listed}\n      ]")
      else()
        list(APPEND fields "      \"${kind}\": \"${values}\"")
      endif()
    endforeach()
    list(JOIN fields ",\n" listed)
    list(APPEND objects "    \"${port}\": {\n${listed}\n    }")
  endforeach()
  list(JOIN objects ",\n" listed)
  set(whole "{\n")
  string(APPEND whole
    "  \"about\": \"Written by cmake-everywhere. Commit this file. Every "
    "value is a fact about something outside this project that has to stay "
    "true: the commit a library was fetched at, the digest of an archive, "
    "and the digest of a port file read from somewhere else. Configure with "
    "-DCME_LOCK_ALL=ON to write it again.\",\n")
  string(APPEND whole "  \"lock\": 1,\n  \"ports\": {\n${listed}\n  }\n}\n")
  set(before "")
  if(EXISTS "${CME_LOCK}")
    file(READ "${CME_LOCK}" before)
  endif()
  if(NOT before STREQUAL whole)
    file(WRITE "${CME_LOCK}" "${whole}")
    message(STATUS "cmake-everywhere: ${CME_LOCK} written")
  endif()
endfunction()

# ---------------------------------------------------------------- registry

# Where an overlay's ports are on this machine. A directory is read where it
# is; a URL is cloned once into the overlay cache.
function(cme_overlay_directory out spec)
  if(IS_DIRECTORY "${spec}")
    set(${out} "${spec}" PARENT_SCOPE)
    return()
  endif()
  set(url "${spec}")
  set(ref "")
  if(url MATCHES "^(.+)#([^#]+)$")
    set(url "${CMAKE_MATCH_1}")
    set(ref "${CMAKE_MATCH_2}")
  endif()
  if(NOT url MATCHES "^(https?://|git://|ssh://|file://|git@)")
    message(FATAL_ERROR
      "cmake-everywhere: the overlay \"${spec}\" is not a directory that "
      "exists and not a URL. An overlay is either a path to a directory of "
      "ports or the URL of a repository of them, optionally #ref.")
  endif()
  find_package(Git QUIET BYPASS_PROVIDER)
  if(NOT GIT_FOUND)
    message(FATAL_ERROR
      "cmake-everywhere: the overlay ${url} has to be cloned and there is no "
      "git on this machine.")
  endif()
  string(SHA256 key "${url}#${ref}")
  string(SUBSTRING "${key}" 0 16 key)
  get_filename_component(leaf "${url}" NAME_WE)
  set(dir "${CME_OVERLAY_CACHE}/${leaf}-${key}")
  if(NOT IS_DIRECTORY "${dir}/.git")
    file(MAKE_DIRECTORY "${CME_OVERLAY_CACHE}")
    set(clone clone --depth 1)
    if(ref)
      list(APPEND clone --branch "${ref}")
    endif()
    message(STATUS "cmake-everywhere: cloning the overlay ${spec}")
    execute_process(
      COMMAND "${GIT_EXECUTABLE}" ${clone} "${url}" "${dir}"
      RESULT_VARIABLE code OUTPUT_VARIABLE said ERROR_VARIABLE said)
    if(NOT code EQUAL 0)
      file(REMOVE_RECURSE "${dir}")
      message(FATAL_ERROR
        "cmake-everywhere: cannot clone the overlay ${spec}:\n${said}")
    endif()
  elseif(CME_OVERLAY_REFRESH AND NOT ref)
    execute_process(
      COMMAND "${GIT_EXECUTABLE}" pull --ff-only
      WORKING_DIRECTORY "${dir}"
      RESULT_VARIABLE code OUTPUT_VARIABLE said ERROR_VARIABLE said)
    if(NOT code EQUAL 0)
      message(FATAL_ERROR
        "cmake-everywhere: cannot update the overlay ${spec}:\n${said}")
    endif()
  endif()
  set(${out} "${dir}" PARENT_SCOPE)
endfunction()

# One value, as it has to be written back into a file that will be read as
# CMake again.
function(cme_quote out value)
  string(REPLACE "\\" "\\\\" value "${value}")
  string(REPLACE "\"" "\\\"" value "${value}")
  set(${out} "${value}" PARENT_SCOPE)
endfunction()

# What a project declared, said again in the file that is installed beside
# it. Features and rules are separate calls made after the port, so they are
# appended to what the port wrote.
function(cme_export_line port text)
  get_property(exported GLOBAL PROPERTY CME_EXPORTED_${port})
  if(exported)
    file(APPEND "${exported}" "${text}\n")
  endif()
endfunction()

# A port file from a URL: one file, from anywhere, with nothing around it.
#
#   cme_port_from_url(https://example.invalid/ports/hello.cmake
#                     SHA256 3f2a...)
#
# The digest is required, because this is code the build reads from a machine
# that is not yours. UNVERIFIED takes it anyway, and is meant to be written
# once while working something out and then removed: the file is fetched
# again on a machine that has not seen it, and nothing says it is the same
# file. Either way it is written into the lock, so a file that changes under
# a project stops the build.
function(cme_port_from_url url)
  cmake_parse_arguments(FROM "UNVERIFIED" "SHA256;NAME" "" ${ARGN})
  if(NOT FROM_SHA256 AND NOT FROM_UNVERIFIED)
    message(FATAL_ERROR
      "cmake-everywhere: cme_port_from_url(${url}) has no SHA256. That file "
      "is CMake this build will read, from somewhere that is not this "
      "project. Give its digest, or say UNVERIFIED and mean it.")
  endif()
  set(name "${FROM_NAME}")
  if(NOT name)
    get_filename_component(name "${url}" NAME)
  endif()
  string(SHA256 key "${url}")
  string(SUBSTRING "${key}" 0 16 key)
  set(file "${CME_OVERLAY_CACHE}/from-url/${key}-${name}")
  if(NOT EXISTS "${file}")
    file(MAKE_DIRECTORY "${CME_OVERLAY_CACHE}/from-url")
    if(FROM_SHA256)
      file(DOWNLOAD "${url}" "${file}" STATUS told
           EXPECTED_HASH SHA256=${FROM_SHA256})
    else()
      file(DOWNLOAD "${url}" "${file}" STATUS told)
    endif()
    list(GET told 0 code)
    if(NOT code EQUAL 0)
      list(GET told 1 said)
      file(REMOVE "${file}")
      message(FATAL_ERROR
        "cmake-everywhere: cannot read the port at ${url}: ${said}")
    endif()
  elseif(FROM_SHA256)
    file(SHA256 "${file}" digest)
    if(NOT digest STREQUAL FROM_SHA256)
      file(REMOVE "${file}")
      message(FATAL_ERROR
        "cmake-everywhere: the copy of ${url} kept at ${file} is not the file "
        "that was asked for. It has been removed; configure again.")
    endif()
  endif()
  set_property(GLOBAL PROPERTY CME_PORT_ORIGIN "the file at ${url}")
  set_property(GLOBAL PROPERTY CME_PORT_DIRECTORY "")
  set_property(GLOBAL PROPERTY CME_PORT_FILE "${file}")
  include("${file}")
  set_property(GLOBAL PROPERTY CME_PORT_ORIGIN "")
  set_property(GLOBAL PROPERTY CME_PORT_FILE "")
  message(STATUS "cmake-everywhere: read the port at ${url}")
endfunction()

# Where a port's source is, said apart from what the port is.
#
# A library describing itself knows its name, its version, its licence, its
# features and what it needs. It does not know where it is: the URL in its
# own CMakeLists is right until somebody forks it, mirrors it, or builds it
# from a tarball, and then it is a lie that is committed. Where to get it is
# whoever wants it from source's to say -- a project, an overlay, a registry
# -- and a port with nothing to say about it is a perfectly good port for a
# library that is installed.
#
#   cme_port_source(hello GITHUB_REPOSITORY me/hello GIT_TAG v1.4.0)
#
# Field by field, and the first to say wins, the same as everything else.
function(cme_port_source port)
  set(fields GIT_REPOSITORY GITHUB_REPOSITORY GITLAB_REPOSITORY GIT_TAG
             GIT_TAG_TEMPLATE GIT_SHALLOW URL URL_HASH SOURCE_SUBDIR VERSION
             SOURCE_FROM)
  cmake_parse_arguments(SOURCE "" "${fields}" "" ${ARGN})
  if(SOURCE_UNPARSED_ARGUMENTS)
    list(JOIN SOURCE_UNPARSED_ARGUMENTS " " extra)
    message(FATAL_ERROR
      "cmake-everywhere: cme_port_source(${port} ...) says ${extra}, and it "
      "only says where a port comes from.")
  endif()
  set(said "cme_port_source(${port}")
  foreach(field IN LISTS fields)
    if("${SOURCE_${field}}" STREQUAL "")
      continue()
    endif()
    get_property(fixed GLOBAL PROPERTY CME_PORT_${port}_FIXED)
    if(NOT field IN_LIST fixed)
      set_property(GLOBAL PROPERTY CME_PORT_${port}_${field}
                   "${SOURCE_${field}}")
      set_property(GLOBAL APPEND PROPERTY CME_PORT_${port}_FIXED "${field}")
      set_property(GLOBAL APPEND_STRING PROPERTY CME_PORT_${port}_RECIPE
                   "source ${field}=${SOURCE_${field}};")
    endif()
    cme_quote(value "${SOURCE_${field}}")
    string(APPEND said " ${field} \"${value}\"")
  endforeach()
  cme_export_line(${port} "${said})")
endfunction()

# What a port needs, added to what it already said it needs. Written by hand
# when a port here is short of something, and written by this when a project
# is installed: what a library asked for while it was built is what it needs,
# and that is a better list than one kept by hand.
function(cme_port_needs port)
  get_property(existing GLOBAL PROPERTY CME_PORT_${port}_DEPENDS)
  # Said by a description installed beside a copy: what that copy asked for
  # while it was built -- remembered as the copy's, so that a copy refused
  # does not choose what the tree built instead depends on.
  get_property(cme_needs_origin GLOBAL PROPERTY CME_PORT_ORIGIN)
  if(cme_needs_origin MATCHES "^the system")
    set_property(GLOBAL APPEND PROPERTY CME_PORT_${port}_DEPENDS_SYSTEM ${ARGN})
  endif()
  foreach(spec IN LISTS ARGN)
    if(NOT spec IN_LIST existing)
      list(APPEND existing "${spec}")
    endif()
  endforeach()
  set_property(GLOBAL PROPERTY CME_PORT_${port}_DEPENDS "${existing}")
  set_property(GLOBAL APPEND_STRING PROPERTY CME_PORT_${port}_RECIPE
               "needs ${ARGN};")
endfunction()

# The members of a family that the installed copy has no separate name for.
#
# A distribution ships Boost as one package, and its CMake config answers
# for the pieces that were compiled: there is a boost_json-config.cmake and
# there is no boost_asio-config.cmake, because asio is headers and there is
# nothing to configure. So asking for asio as a component is asking the
# installed copy for a word it does not have, and it answers no about all
# of Boost -- which is why only the compiled pieces are asked for.
#
# What is left is a member whose headers are there, in the copy that was
# found, with nothing defining the target a consumer writes. That target is
# those headers: the port says which member it is, the family says what an
# installed copy calls its headers, and the two are put together here
# rather than the build ending with "Boost::asio was not found".
function(cme_system_header_members port package features)
  set(cme_built_members "")
  cme_port_field(headers ${port} SYSTEM_HEADER_TARGET)
  if(NOT headers OR NOT TARGET ${headers})
    return()
  endif()
  set(made "")
  foreach(feature IN LISTS features)
    cme_feature_field(separate ${port} ${feature} SYSTEM_COMPONENT)
    if(separate)
      # Compiled, so the installed copy either has it as a component or
      # does not have it at all. Not something headers can stand in for.
      continue()
    endif()
    cme_feature_field(depends ${port} ${feature} DEPENDS)
    foreach(spec IN LISTS depends)
      cme_split_requirement("${spec}" member unused unused_features)
      # A member asked for with a feature no installed copy has -- Boost.PFR
      # as a module -- is built here, on its own, and whatever it needs of
      # the rest is asked for the same way; the installed umbrella still
      # answers for everything else. Modules are a choice per library, and
      # most of Boost has no interface unit to build.
      cme_enabled_features(${member} member_features)
      set(member_here FALSE)
      foreach(member_feature IN LISTS member_features)
        cme_feature_field(built_here ${member} ${member_feature} BUILT_HERE)
        if(built_here)
          set(member_here TRUE)
        endif()
      endforeach()
      if(member_here)
        list(APPEND cme_built_members "${member}")
        continue()
      endif()
      cme_port_field(targets ${member} TARGETS)
      foreach(target IN LISTS targets)
        if(TARGET ${target})
          continue()
        endif()
        add_library(${target} INTERFACE IMPORTED GLOBAL)
        set_property(TARGET ${target} APPEND PROPERTY
                     INTERFACE_LINK_LIBRARIES ${headers})
        list(APPEND made "${target}")
      endforeach()
    endforeach()
  endforeach()
  if(made)
    list(REMOVE_DUPLICATES made)
    list(JOIN made ", " listed)
    message(STATUS
      "cmake-everywhere: the ${package} installed here has no separate "
      "target for ${listed}, which are headers in it, so they are its "
      "headers (${headers})")
  endif()
  # After every header member is there: a member built here needs some of
  # them, and those are the installed ones, not built again beside it.
  if(cme_built_members)
    list(REMOVE_DUPLICATES cme_built_members)
  endif()
  foreach(member IN LISTS cme_built_members)
    cme_enabled_features(${member} member_features)
    cme_port_field(member_names ${member} PROVIDES)
    list(GET member_names 0 member_package)
    message(STATUS
      "cmake-everywhere: ${member} is asked for with "
      "${member_features}, which the ${package} installed here does not "
      "have, so ${member} alone is built here")
    cme_find_package(${member_package} QUIET REQUIRED
                     COMPONENTS ${member_features})
  endforeach()
endfunction()

# What the port promises, made out of what the machine defined.
#
# A config file a distribution ships defines the targets its upstream
# exports, under upstream's names: glfw3Config.cmake defines glfw. A port
# promises a name of its own -- the one it tells consumers to write -- and
# for a library built here the adapter makes it. Nothing makes it for a
# library that was found, and the port already says what a bare name means,
# so that is what it is made from.
function(cme_alias_system_targets port)
  cme_port_field(names ${port} LINK_NAMES)
  foreach(pair IN LISTS names)
    if(NOT pair MATCHES "^([^=]+)=(.+)$")
      continue()
    endif()
    set(from "${CMAKE_MATCH_1}")
    set(to "${CMAKE_MATCH_2}")
    if(TARGET ${to} OR NOT TARGET ${from})
      continue()
    endif()
    # An alias of an alias is refused, so what the other one points at is
    # what this one points at.
    get_target_property(behind ${from} ALIASED_TARGET)
    if(behind)
      set(from "${behind}")
    endif()
    add_library(${to} ALIAS ${from})
  endforeach()
endfunction()

# Whether what a port promised is there, after it was answered.
#
# A consumer writes the name the port promises, and a name that nothing
# defines is not refused where it is written -- CMake gets to the end of
# the configure and says the target was not found, with no word about which
# library it belongs to or where it came from.
function(cme_check_promised port package how)
  cme_port_targets(promised ${port})
  set(missing "")
  foreach(target IN LISTS promised)
    if(NOT TARGET ${target})
      list(APPEND missing "${target}")
    endif()
  endforeach()
  if(NOT missing)
    return()
  endif()
  list(JOIN missing ", " listed)
  message(WARNING
    "cmake-everywhere: ${package} was answered ${how}, and ${listed} -- "
    "which the ${port} port says it produces -- is not defined. Something "
    "that links it will be told at the end of the configure that a target "
    "was not found. What the copy on this machine defines and what this "
    "port promises are not the same names, and the port has to say so in "
    "LINK_NAMES.")
endfunction()

# A name the copy being built here will define, that is already taken.
#
# The machine's copy is looked for first, and finding one defines the
# targets its config file declares -- under the names upstream uses, since
# it is the same upstream. When that copy is then refused, for a feature it
# was not built with, those definitions stay: nothing removes a target in
# CMake. add_subdirectory then says "cannot create target glfw because an
# imported target with the same name already exists", once per line of the
# library's own CMakeLists, about the library rather than about the
# decision that led there.
function(cme_note_name_clash port package)
  cme_port_field(names ${port} LINK_NAMES)
  set(clashing "")
  foreach(pair IN LISTS names)
    if(NOT pair MATCHES "^([^=]+)=")
      continue()
    endif()
    set(name "${CMAKE_MATCH_1}")
    if(NOT TARGET ${name})
      continue()
    endif()
    get_target_property(imported ${name} IMPORTED)
    if(imported)
      list(APPEND clashing "${name}")
    endif()
  endforeach()
  if(NOT clashing)
    return()
  endif()
  list(JOIN clashing ", " listed)
  string(TOUPPER "${package}" upper)
  # Fatal, because what follows is not a build that might work. The library
  # is about to be added as a subdirectory, its first add_library will be
  # refused, and every command that would have configured that target then
  # fails on its own -- thirty errors about IMPORTED targets, none of which
  # names the copy on this machine or the decision that was made about it.
  # This says both, once, before any of that.
  message(FATAL_ERROR
    "cmake-everywhere: ${package} is built here, and ${listed} is already "
    "an imported target -- the copy on this machine was looked at, refused, "
    "and what it defined cannot be undefined. CMake will not create "
    "${listed} a second time. Configure with -DCME_SYSTEM_${upper}=OFF so "
    "that copy is not looked at, or with what it is missing installed so it "
    "can be used.")
endfunction()

# A port describes one library: where it comes from, what it needs, and what
# find_package names it answers to. Ports only declare; nothing is fetched
# until something asks for it.
function(cme_declare_port)
  # What this build can do, worked out the first time a port asks and read
  # by all of them.
  cme_machine_capabilities()
  set(one NAME VERSION GIT_REPOSITORY GITHUB_REPOSITORY GITLAB_REPOSITORY
          GIT_TAG URL URL_HASH SOURCE_SUBDIR OVERLAY SYSTEM_PACKAGE
          POLICY_MINIMUM GIT_TAG_TEMPLATE GIT_SHALLOW EXTERNAL IMPORT
          PORTS_FROM UNLOCKED FAMILY VIRTUAL SOURCE_FROM SOURCE_ONLY SYSTEM
          STORE
          ARRANGEMENT SYSTEM_HEADER_TARGET CONFIGURE
          INSTALLED_INCLUDE SOURCE_DIR MACHINE
          # What a crate is built as: which package of a workspace, which
          # manifest, which target triple, where its generated headers land,
          # and whether the features it has by default are wanted.
          CARGO_PACKAGE CARGO_MANIFEST CARGO_TARGET CARGO_INCLUDE
          CARGO_NO_DEFAULT_FEATURES)
  # CHECK_HEADER takes more than one, for a header that has to be included
  # after another: x264.h says "You must include stdint.h before x264.h" and
  # does not do it itself, so a check that includes it alone reports a
  # library that cannot be used as a library whose types are missing.
  #
  # SYSTEM_CODE is a program, and a program has semicolons in it.
  # cmake_parse_arguments splits every argument on semicolons, so a
  # one-value keyword would keep the text up to the first statement and drop
  # the rest -- which is what happened, and what the compiler then reported
  # as a missing brace on the last line it was given.
  set(many CARGO_FEATURES
           PROVIDES OPTIONS DEPENDS SYSTEM_PKGCONFIG PKGCONFIG_NAMES PKGCONFIG_VARIABLES PROBE_SYMBOLS
           SYSTEM_CODE
           EXCLUDES LICENSE
           LINK_NAMES TARGETS SYSTEMS PROGRAMS CHECK_HEADER
           GN_ARGS GN_TARGETS GN_CONFIRM GN_IN_TREE IMPORT_TARGETS
           CONFIGURE_ARGS CONFIGURE_CROSS CONFIGURE_INSTALL INSTALLED_TARGETS PATCHES
           TREES)
  cmake_parse_arguments(PORT "" "${one}" "${many}" ${ARGN})
  if(NOT PORT_NAME)
    message(FATAL_ERROR "cmake-everywhere: a port with no NAME")
  endif()
  if(NOT PORT_PROVIDES)
    set(PORT_PROVIDES "${PORT_NAME}")
  endif()
  # A project declaring itself has already said its version once.
  if(NOT PORT_VERSION AND PROJECT_NAME AND PORT_NAME STREQUAL PROJECT_NAME
     AND PROJECT_VERSION)
    set(PORT_VERSION "${PROJECT_VERSION}")
  endif()
  # The first place that names a port is the place it comes from. A project
  # declares before anything is loaded, overlays are loaded before the
  # registry, so this ordering is what lets either of them correct what is
  # below without arranging anything with anybody.
  get_property(known GLOBAL PROPERTY CME_PORTS)
  get_property(origin GLOBAL PROPERTY CME_PORT_ORIGIN)
  if(NOT origin)
    set(origin "the project")
  endif()
  # Two sides know two different things about the same library, and both are
  # right. A project knows where to get it, because it chose it; the library
  # knows what it is, what it needs and what it is licensed under, because it
  # is the library. Neither list is complete and neither should overwrite the
  # other, so a second declaration of a port fills in what the first did not
  # say and changes nothing that it did.
  set(merging FALSE)
  if("${PORT_NAME}" IN_LIST known)
    set(merging TRUE)
    get_property(first GLOBAL PROPERTY CME_PORT_${PORT_NAME}_ORIGIN)
    # Kept rather than said. A machine with ports installed in it declares
    # every one of them at the head of every build, and a build that uses two
    # of them does not want to read about the other forty -- so this is said
    # when something asks for the port, and never for a port nothing asks
    # for.
    set_property(GLOBAL APPEND PROPERTY CME_PORT_${PORT_NAME}_NOTES
                 "${PORT_NAME} comes from ${first}; ${origin} only fills in what it did not say")
  endif()
  get_property(directory GLOBAL PROPERTY CME_PORT_DIRECTORY)
  if(NOT merging)
    set_property(GLOBAL PROPERTY CME_PORT_${PORT_NAME}_ORIGIN "${origin}")
  endif()
  # A port that came from somewhere else is code this build reads, and it can
  # be edited where it lives without a line of this project changing. Where it
  # lies is remembered here; whether the lock says anything about it is decided
  # when somebody asks for the port.
  #
  # Not the record of a copy installed here, though, whether it declares the
  # port or fills in a declaration made before it: that is no port file a
  # build from source reads, but what the copy is -- its version, features
  # and revision, each checked as such -- written anew by every install. Held
  # to the lock as a port file, its digest was never the one locked, and the
  # installed copy was refused before anything asked whether it is taken
  # ("the lock says splice port is ...").
  if(NOT origin STREQUAL "the project" AND NOT origin MATCHES "^the system")
    get_property(cme_declared_from GLOBAL PROPERTY CME_PORT_FILE)
    if(cme_declared_from AND EXISTS "${cme_declared_from}")
      set_property(GLOBAL PROPERTY CME_PORT_${PORT_NAME}_FILE
                   "${cme_declared_from}")
    endif()
  endif()
  get_property(asked GLOBAL PROPERTY CME_UNLOCK_ASKED_${PORT_NAME})
  if(PORT_UNLOCKED OR (asked AND asked STREQUAL origin))
    set_property(GLOBAL PROPERTY CME_PORT_${PORT_NAME}_UNLOCKED TRUE)
  endif()
  get_property(known_directory GLOBAL PROPERTY CME_PORT_${PORT_NAME}_DIR)
  if(directory AND NOT known_directory)
    # The adapters and the overlay of a port live beside its port.cmake, so a
    # declaration that has a directory brings one even when it is not first.
    set_property(GLOBAL PROPERTY CME_PORT_${PORT_NAME}_DIR "${directory}")
  endif()
  # And every directory that declared it, not only the first.
  #
  # A decentralised port is declared in more than one place: an overlay says
  # where the sources are, the registry says what the library is and what it
  # carries. The patches are beside the file that named them, and the files
  # that decide what this port does are all of them -- so both questions are
  # asked of the whole list rather than of whichever came first.
  if(directory)
    get_property(said GLOBAL PROPERTY CME_PORT_${PORT_NAME}_DIRS)
    if(NOT directory IN_LIST said)
      set_property(GLOBAL APPEND PROPERTY CME_PORT_${PORT_NAME}_DIRS
                   "${directory}")
    endif()
  endif()
  # Whether somebody other than the library says what it is.
  #
  # A port with a file in the registry, in an overlay or at a URL was
  # described by whoever wrote that file, and a name it does not declare is
  # not a feature of it. A port file the library wrote about itself is
  # another thing: installed into a prefix, or shipped in its own tree, it
  # says what that copy of the library declared -- and the copy about to be
  # built may declare more. An old skiff installed on the machine, with no
  # features at all, was enough to make every component a project asked of
  # the skiff it builds read as somebody else's, and dropped: the installed
  # copy was refused for being old, and still decided how the new one was
  # built.
  if(directory AND NOT origin MATCHES "^the system"
     AND NOT origin MATCHES " library itself$")
    set_property(GLOBAL PROPERTY CME_PORT_${PORT_NAME}_DESCRIBED TRUE)
  endif()
  # What the port said, for a port that has no file of its own to hash.
  set(recipe "")
  foreach(field IN LISTS one many)
    string(APPEND recipe "${field}=${PORT_${field}};")
  endforeach()
  # Appended rather than set: every declaration that contributed to a port is
  # part of what the port is, and so part of the name its build is kept under.
  set_property(GLOBAL APPEND_STRING PROPERTY CME_PORT_${PORT_NAME}_RECIPE
               "${recipe}")

  # Written out and installed, when this is the project's own declaration.
  #
  # Not when it came from an overlay, the registry, or a library this build
  # fetched: those are somebody else's to publish. This is the project saying
  # what it needed, so that whoever installs the project gets to know it
  # without fetching the project.
  if(CME_EXPORT_PORTS AND NOT merging AND origin STREQUAL "the project"
     AND CMAKE_CURRENT_SOURCE_DIR STREQUAL CMAKE_SOURCE_DIR)
    if(PORT_OVERLAY)
      message(STATUS
        "cmake-everywhere: ${PORT_NAME} is not exported: its OVERLAY "
        "${PORT_OVERLAY} is a directory beside a port file, and a port "
        "declared in a CMakeLists has no directory")
    else()
      # Whose file this is.
      #
      # A port directory in a prefix holds one file that is a statement about
      # the copy installed there -- what version it is, which revision, what
      # it was built with -- and that file is port.cmake, written by the
      # build that installed the library.
      #
      # A project also declares ports for libraries it merely needs, because
      # whoever installs this project has to be able to resolve them without
      # fetching this project first. Those are declarations and not records:
      # nothing of those libraries is installed here, they are added to this
      # build with EXCLUDE_FROM_ALL. Writing them to the same port.cmake
      # overwrote the record the library's own install had left, and a record
      # that says nothing about its revision is a copy that is taken for any
      # pin -- which is how a client pinning one skiff was compiled against
      # another. So they go beside it, under the name of who needs them.
      set(mine FALSE)
      if(PORT_NAME STREQUAL PROJECT_NAME OR
         (PORT_SOURCE_DIR AND PORT_SOURCE_DIR STREQUAL CMAKE_SOURCE_DIR))
        set(mine TRUE)
      endif()
      if(mine)
        set(exported "${CMAKE_BINARY_DIR}/cme-ports/${PORT_NAME}/port.cmake")
      else()
        set(exported
            "${CMAKE_BINARY_DIR}/cme-ports/${PORT_NAME}/needed-by-${PROJECT_NAME}.cmake")
      endif()
      set_property(GLOBAL PROPERTY CME_EXPORT_IS_RECORD_${PORT_NAME} ${mine})
      set(text "# Written by cmake-everywhere from the declaration in\n")
      string(APPEND text "# ${CMAKE_CURRENT_SOURCE_DIR}.\n#\n")
      string(APPEND text
        "# A VERSION here is the version of the copy this was installed "
        "beside.\n# It is what is here, not what this library can be: with "
        "GIT_TAG_TEMPLATE\n# or a port of your own, another version of it is "
        "a build away.\ncme_declare_port(\n")
      foreach(field IN LISTS one)
        if(NOT "${PORT_${field}}" STREQUAL "")
          cme_quote(value "${PORT_${field}}")
          string(APPEND text "  ${field} \"${value}\"\n")
        endif()
      endforeach()
      foreach(field IN LISTS many)
        if(PORT_${field})
          set(items "")
          foreach(item IN LISTS PORT_${field})
            cme_quote(value "${item}")
            string(APPEND items " \"${value}\"")
          endforeach()
          string(APPEND text "  ${field}${items}\n")
        endif()
      endforeach()
      string(APPEND text ")\n")
      file(WRITE "${exported}" "${text}")
      set_property(GLOBAL PROPERTY CME_EXPORTED_${PORT_NAME} "${exported}")
      set_property(GLOBAL APPEND PROPERTY CME_EXPORTING "${PORT_NAME}")
      # The project's own port, installed now. One it only needs, at the
      # end: what is installed beside the project for it is the library's own
      # declaration where the library has one, and the project's only where
      # it has none (cme_finish_exports).
      if(mine)
        install(FILES "${exported}"
                DESTINATION "${CME_EXPORT_DESTINATION}/${PORT_NAME}")
      endif()
      # The install rule is made now, when the path is known. What goes in
      # the file is finished at the end of the configuration, when what this
      # project actually asked for is known.
      cme_schedule_finish()
    endif()
  endif()

  # What a library declares about itself, from its own tree -- as it said
  # it: what is installed beside a project that needs it, in place of the
  # project's declaration of it, which says what that project pinned.
  if(origin STREQUAL "the ${PORT_NAME} library itself")
    set(own "# The ${PORT_NAME} library's own declaration, from its tree.\ncme_declare_port(\n")
    foreach(field IN LISTS one)
      if(NOT "${PORT_${field}}" STREQUAL "")
        cme_quote(value "${PORT_${field}}")
        string(APPEND own "  ${field} \"${value}\"\n")
      endif()
    endforeach()
    foreach(field IN LISTS many)
      if(PORT_${field})
        set(items "")
        foreach(item IN LISTS PORT_${field})
          cme_quote(value "${item}")
          string(APPEND items " \"${value}\"")
        endforeach()
        string(APPEND own "  ${field}${items}\n")
      endif()
    endforeach()
    string(APPEND own ")\n")
    set_property(GLOBAL PROPERTY CME_OWN_DECLARATION_${PORT_NAME} "${own}")
  endif()

  get_property(fixed GLOBAL PROPERTY CME_PORT_${PORT_NAME}_FIXED)
  foreach(field IN LISTS one many)
    # Not what cme_port_source already said, and not what an earlier
    # declaration said either.
    if(field IN_LIST fixed)
      continue()
    endif()
    if(merging)
      get_property(said GLOBAL PROPERTY CME_PORT_${PORT_NAME}_${field})
      set(overrules FALSE)
      # Two things are declared by the same command and are not the same
      # kind of thing. Where a library is, and which library it is, are the
      # project's: it chose it. What this tree turns out to be -- which
      # version it is and what it is licensed under -- is the tree's, and a
      # project that named a tag and guessed at the rest guessed. So a
      # library speaking about itself overrules a description of it.
      get_property(speaking_for GLOBAL PROPERTY CME_READING_FOR)
      if(speaking_for STREQUAL PORT_NAME AND field MATCHES "^(VERSION|LICENSE)$"
         AND NOT "${PORT_${field}}" STREQUAL ""
         AND NOT "${said}" STREQUAL "${PORT_${field}}")
        set(overrules TRUE)
        message(STATUS
          "cmake-everywhere: ${PORT_NAME} was declared with ${field} ${said} "
          "and the tree that was fetched says ${PORT_${field}}; the tree is "
          "what is being built")
      endif()
      # And where a library comes from is the project's to say.
      #
      # A description installed on this machine is declared at the head of
      # every build, so it is always the first to name the port -- and "the
      # first to name it is where it comes from" then means a copy installed
      # once decides which revision every build on that machine gets, however
      # plainly the project pinned another. Which library this is, what it
      # needs and what it is licensed under is what such a description knows;
      # which revision to build is not its business, and saying so cost a day
      # of wondering why a pinned commit was fetched and a different one
      # arrived.
      get_property(named_by GLOBAL PROPERTY CME_PORT_${PORT_NAME}_ORIGIN)
      if(origin STREQUAL "the project" AND named_by MATCHES "^the system"
         AND field MATCHES
             "^(GIT_TAG|GIT_REPOSITORY|GITHUB_REPOSITORY|GITLAB_REPOSITORY|URL|URL_HASH|SOURCE_DIR)$"
         AND NOT "${PORT_${field}}" STREQUAL ""
         AND NOT "${said}" STREQUAL "${PORT_${field}}")
        set(overrules TRUE)
        message(STATUS
          "cmake-everywhere: ${PORT_NAME} ${field} is ${said} in the "
          "description installed here and ${PORT_${field}} in this project; "
          "the project chose the library, so the project's is taken")
      endif()
      if(NOT overrules)
        if(NOT "${said}" STREQUAL "" OR "${PORT_${field}}" STREQUAL "")
          continue()
        endif()
      endif()
    endif()
    set_property(GLOBAL PROPERTY CME_PORT_${PORT_NAME}_${field}
      "${PORT_${field}}")
    # And who said it, where anything was said: a field filled in from a
    # description installed beside a copy speaks for that copy.
    if(NOT "${PORT_${field}}" STREQUAL "")
      set_property(GLOBAL PROPERTY CME_PORT_${PORT_NAME}_${field}_FROM
                   "${origin}")
      if(field STREQUAL "DEPENDS" AND origin MATCHES "^the system")
        set_property(GLOBAL APPEND PROPERTY CME_PORT_${PORT_NAME}_DEPENDS_SYSTEM
                     ${PORT_DEPENDS})
      endif()
    endif()
    # A version out of a description that was installed beside a library is
    # the version of that copy. It is remembered as such, because it must
    # never be the reason something is not built.
    if(field STREQUAL "VERSION" AND origin MATCHES "^the system")
      set_property(GLOBAL PROPERTY CME_PORT_${PORT_NAME}_VERSION_INSTALLED
                   TRUE)
    endif()
  endforeach()
  if(NOT merging)
    set_property(GLOBAL APPEND PROPERTY CME_PORTS "${PORT_NAME}")
  endif()
  # The name a project writes in find_package() is not the name the library
  # calls itself: FLAC, Ogg and SndFile are all spelled several ways.
  foreach(name IN LISTS PORT_PROVIDES)
    set_property(GLOBAL PROPERTY CME_PROVIDER_${name} "${PORT_NAME}")
  endforeach()

  # More declarations, attached to a library by whoever declared it -- for a
  # library that needs libraries nobody has ported and has never heard of any
  # of this. The path is the declaring side's own, because that is whose file
  # it is: a library that wants to carry its own puts it in the tree under
  # the name cmake/source-ports.cmake looks for, and says nothing.
  if(PORT_PORTS_FROM)
    set(attached "${PORT_PORTS_FROM}")
    if(NOT IS_ABSOLUTE "${attached}")
      set(attached "${CMAKE_CURRENT_SOURCE_DIR}/${attached}")
    endif()
    if(NOT EXISTS "${attached}")
      message(FATAL_ERROR
        "cmake-everywhere: the ${PORT_NAME} port says its other declarations "
        "are in ${PORT_PORTS_FROM}, and there is no such file at ${attached}.")
    endif()
    include("${attached}")
  endif()
endfunction()

# What a library can optionally be. A feature is not a group of libraries --
# that was a bad idea and it is gone -- it is one capability of one library,
# with the arguments that turn it on and whatever else it then needs:
#
#   cme_port_feature(skia vulkan
#     GN_ARGS "skia_use_vulkan=true"
#     SUMMARY "the Vulkan backend")
#
# Features are additive and they compose by union, the way versions compose
# by maximum: if anything in the build needs skia with Vulkan, the one Skia
# in the build has Vulkan.
# A feature of a port, which is a thing the library can be built with.
#
# A feature named _machine_<something> is not one anybody asks for: it is on
# exactly where the machine being built for can do that something, and off
# where it cannot. _machine_threads is on where there are threads --
# everywhere except a wasm build compiled without -pthread -- and
# _machine_simd where there are the SIMD instructions. What can be named
# after _machine_ is what cme_machine_capabilities works out.
# AT_USE says a feature is not a fact about how a copy was built but one of
# the ways a copy may be taken. A library that installs both its module
# interfaces and the headers generated from them is one copy that answers to
# either, and asking for one of them is no reason to build it again -- so such
# a feature is never matched against what the copy was built with, and is put
# to the copy as a component instead, which is what a CMake package config
# reads out of <name>_FIND_COMPONENTS.
#
# Its OPTIONS still apply where the port is built: there the choice has to be
# made, because there only one of them is being made.
function(cme_port_feature port feature)
  cmake_parse_arguments(FEATURE "AT_USE;BUILT_HERE" "SUMMARY;SINCE"
    "GN_ARGS;GN_CONFIRM;GN_TARGETS;OPTIONS;DEPENDS;IMPLIES;CONFLICTS;EXCLUDES;SYSTEM_HEADERS;SYSTEM_SYMBOLS;SYSTEM_CODE;SYSTEM_COMPONENT;CONFIGURE_ARGS;PATCHES;TARGETS;TREES;DEFAULT"
    ${ARGN})
  set_property(GLOBAL APPEND PROPERTY CME_PORT_${port}_FEATURES "${feature}")
  set_property(GLOBAL APPEND_STRING PROPERTY CME_PORT_${port}_RECIPE
    "feature ${feature}=${ARGN};")
  set(said "cme_port_feature(${port} ${feature}")
  foreach(item IN LISTS ARGN)
    cme_quote(value "${item}")
    string(APPEND said " \"${value}\"")
  endforeach()
  cme_export_line(${port} "${said})")
  # A name somebody asked of this port before there was anything by that name
  # to ask for: the port was partial, and this declaration is what explains
  # the ask. COMPONENTS is a requirement and OPTIONAL_COMPONENTS is not, and
  # the two are recorded where each belongs -- late, but before anything that
  # reads what this port was asked for runs again.
  get_property(cme_was_asked GLOBAL PROPERTY CME_ASKED_COMPONENTS_${port})
  get_property(cme_was_wanted GLOBAL PROPERTY CME_WANTED_COMPONENTS_${port})
  if("${feature}" IN_LIST cme_was_asked)
    get_property(cme_already GLOBAL PROPERTY CME_REQUIRED_FEATURES_${port})
    if(NOT "${feature}" IN_LIST cme_already)
      set_property(GLOBAL APPEND PROPERTY CME_REQUIRED_FEATURES_${port}
                   "${feature}")
    endif()
  elseif("${feature}" IN_LIST cme_was_wanted)
    get_property(cme_already GLOBAL PROPERTY CME_WANTED_FEATURES_${port})
    if(NOT "${feature}" IN_LIST cme_already)
      set_property(GLOBAL APPEND PROPERTY CME_WANTED_FEATURES_${port}
                   "${feature}")
    endif()
  endif()
  foreach(field GN_ARGS GN_CONFIRM GN_TARGETS OPTIONS DEPENDS SUMMARY IMPLIES
                CONFLICTS
                EXCLUDES SYSTEM_HEADERS SYSTEM_SYMBOLS SYSTEM_CODE SYSTEM_COMPONENT
                CONFIGURE_ARGS PATCHES TARGETS TREES
                DEFAULT AT_USE BUILT_HERE SINCE)
    set_property(GLOBAL PROPERTY CME_FEATURE_${port}_${feature}_${field}
      "${FEATURE_${field}}")
  endforeach()
endfunction()

function(cme_feature_field out port feature field)
  get_property(value GLOBAL PROPERTY CME_FEATURE_${port}_${feature}_${field})
  set(${out} "${value}" PARENT_SCOPE)
endfunction()

# What a port hands back: what it declares, and what the features that are on
# add to it.
#
# A library with a part that is only built when it is asked for produces that
# part's target only when it is asked for. Promising it in the port would be
# promising something that is not always there, and a port that promises a
# target it did not define is a warning on every build that does without it.
function(cme_port_targets out port)
  cme_port_field(cme_declared_targets ${port} TARGETS)
  cme_enabled_features(${port} cme_targets_features)
  foreach(cme_target_feature IN LISTS cme_targets_features)
    get_property(cme_extra_targets GLOBAL PROPERTY
                 CME_FEATURE_${port}_${cme_target_feature}_TARGETS)
    list(APPEND cme_declared_targets ${cme_extra_targets})
  endforeach()
  if(cme_declared_targets)
    list(REMOVE_DUPLICATES cme_declared_targets)
  endif()
  set(${out} "${cme_declared_targets}" PARENT_SCOPE)
endfunction()

# The features a project wants from a library it did not write the
# find_package call for:
#
#   cme_features(skia vulkan pdf)
#
# find_package(Skia COMPONENTS vulkan) says the same thing and is understood
# too. Skia has no find_package convention to obey -- nobody wrote one -- so
# both spellings are ours.
function(cme_features port)
  set(chosen "${CME_FEATURES_${port}}")
  set(refused "${CME_FEATURES_OFF_${port}}")
  foreach(name IN LISTS ARGN)
    if(name MATCHES "^-(.+)$")
      list(APPEND refused "${CMAKE_MATCH_1}")
    else()
      list(APPEND chosen "${name}")
    endif()
  endforeach()
  if(chosen)
    list(REMOVE_DUPLICATES chosen)
  endif()
  if(refused)
    list(REMOVE_DUPLICATES refused)
  endif()
  foreach(name IN LISTS chosen)
    if(name IN_LIST refused)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} is asked for ${name} and refused ${name} "
        "in the same breath.")
    endif()
  endforeach()
  set(CME_FEATURES_${port} "${chosen}" CACHE STRING
    "Features wanted from the ${port} port" FORCE)
  set(CME_FEATURES_OFF_${port} "${refused}" CACHE STRING
    "Features refused from the ${port} port" FORCE)
endfunction()

# A named set of decisions, kept as a file of cme_features calls beside the
# registry. A project states one instead of restating the same twenty lines.
function(cme_profile name)
  set(file "${CME_REGISTRY}/../profiles/${name}.cmake")
  if(NOT EXISTS "${file}")
    file(GLOB available "${CME_REGISTRY}/../profiles/*.cmake")
    set(names "")
    foreach(one IN LISTS available)
      get_filename_component(one "${one}" NAME_WE)
      list(APPEND names "${one}")
    endforeach()
    message(FATAL_ERROR
      "cmake-everywhere: there is no profile called ${name}. There is: ${names}")
  endif()
  include("${file}")
endfunction()

# Platforms, as features every port has whether it declares them or not.
#
# Nothing asks for android: a build either is for Android or it is not, and
# the toolchain already answered. So these are not requested and cannot be
# refused -- they are turned on by what is being built for, for every port at
# once, and a port that has something to say about a platform says it the way
# it says everything else:
#
#   cme_port_feature(skia android GN_ARGS "skia_use_egl=true" DEPENDS oboe)
#   cme_port_rule(skia WITH android CONFLICTS x11)
#
# A port that says nothing about a platform never sees the name: it is added
# to the features of the ports that declare it or name it in a rule, and to
# nothing else.
set(CME_PLATFORM_FEATURES
  android linux windows macos ios freebsd openbsd netbsd wasm
  CACHE INTERNAL "feature names that name a platform rather than a choice")

# The ones that are true of this build. One name, not a family: android is
# not linux here, because what a port does differently on Android it does
# differently from Linux.
function(cme_platform_features out)
  if(CMAKE_SYSTEM_NAME STREQUAL "Emscripten")
    set(names wasm)
  elseif(ANDROID OR CMAKE_SYSTEM_NAME STREQUAL "Android")
    set(names android)
  elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    set(names linux)
  elseif(CMAKE_SYSTEM_NAME MATCHES "^(iOS|watchOS|tvOS|visionOS)$")
    set(names ios)
  elseif(CMAKE_SYSTEM_NAME STREQUAL "Darwin")
    set(names macos)
  elseif(CMAKE_SYSTEM_NAME MATCHES "^(Windows|WindowsStore|MSYS|CYGWIN)")
    set(names windows)
  else()
    # A system this does not have a name for is still a system, and a port
    # for it can still say so: QNX becomes qnx, and only a port that names
    # qnx ever sees it.
    string(TOLOWER "${CMAKE_SYSTEM_NAME}" names)
  endif()
  set(${out} "${names}" PARENT_SCOPE)
endfunction()

# A system as CMake spells it, in the spelling used here. A port says
# SYSTEMS Android or SYSTEMS Darwin, because that is what a toolchain file
# sets, and the names above are lowercase and shorter in two places.
function(cme_platform_name out name)
  string(TOLOWER "${name}" lowered)
  if(lowered STREQUAL "darwin")
    set(lowered "macos")
  elseif(lowered STREQUAL "emscripten")
    set(lowered "wasm")
  elseif(lowered MATCHES "^(ios|watchos|tvos|visionos)$")
    set(lowered "ios")
  elseif(lowered MATCHES "^(windowsstore|msys|cygwin)$")
    set(lowered "windows")
  endif()
  set(${out} "${lowered}" PARENT_SCOPE)
endfunction()

# Whether a port is for the platform this build is going to.
#
# Asked of the platform rather than of CMAKE_SYSTEM_NAME, because those are
# not always the same sentence: this project's Android toolchain compiles
# against bionic with an aarch64-linux-android triple and sets
# CMAKE_SYSTEM_NAME to Linux, so oboe -- which is Android's and says so --
# was refused to an Android build for being Linux.
function(cme_port_for_here out port)
  cme_port_field(systems ${port} SYSTEMS)
  if(NOT systems)
    set(${out} TRUE PARENT_SCOPE)
    return()
  endif()
  cme_platform_features(here)
  set(result FALSE)
  foreach(system IN LISTS systems)
    cme_platform_name(spelled "${system}")
    if(spelled IN_LIST here)
      set(result TRUE)
    endif()
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

function(cme_platform_feature out name)
  set(result FALSE)
  if(name IN_LIST CME_PLATFORM_FEATURES)
    set(result TRUE)
  endif()
  cme_platform_features(here)
  if(name IN_LIST here)
    set(result TRUE)
  endif()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Whether this port has anything to say about a platform: it declares a
# feature by that name, or one of its rules names it.
#
# Everything else -- every port that builds the same way everywhere -- is
# left alone. The name would otherwise join its enabled features, and from
# there its identity key, the line the log prints about it and what an
# installed copy says it was built with, in all of which it would say
# nothing: every port in the build was built for the same platform.
function(cme_port_minds_platform out port feature)
  set(result FALSE)
  cme_port_field(declared ${port} FEATURES)
  if(feature IN_LIST declared)
    set(result TRUE)
  endif()
  get_property(rules GLOBAL PROPERTY CME_RULES_${port})
  set(index 0)
  foreach(rule IN LISTS rules)
    get_property(arguments GLOBAL PROPERTY CME_RULE_${port}_${index})
    math(EXPR index "${index} + 1")
    if(feature IN_LIST arguments)
      set(result TRUE)
    endif()
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# The platforms this build is for, kept to the ones the port minds.
function(cme_port_platform_features port out)
  cme_platform_features(names)
  set(result "")
  foreach(feature IN LISTS names)
    cme_port_minds_platform(minds ${port} ${feature})
    if(minds)
      list(APPEND result "${feature}")
    endif()
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Whether policy says this feature may not be on. A project that asks a
# library for something directly outranks a blanket rule about every library.
function(cme_feature_refused out port feature)
  # A platform is not a policy question. -android in CME_DEFAULT_FEATURES
  # would otherwise switch off what the toolchain decided, and the library
  # would be built as if it were not on Android while being on Android.
  cme_platform_feature(platform "${feature}")
  if(platform)
    set(${out} FALSE PARENT_SCOPE)
    return()
  endif()
  set(result FALSE)
  if("-${feature}" IN_LIST CME_DEFAULT_FEATURES)
    set(result TRUE)
  endif()
  if(feature IN_LIST CME_FEATURES_${port})
    set(result FALSE)
  endif()
  if(feature IN_LIST CME_FEATURES_OFF_${port})
    set(result TRUE)
  endif()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# A rule about a whole library rather than about one feature:
#
#   cme_port_rule(skia AT_MOST_ONE_OF fontconfig fontmgr-directory)
#   cme_port_rule(skia AT_LEAST_ONE_OF gl vulkan)
#   cme_port_rule(skia EXACTLY_ONE_OF a b c)
#   cme_port_rule(skia WITHOUT zlib DEPENDS miniz)
#   cme_port_rule(skia WITH gl AT_LEAST_ONE_OF egl x11)
#
# The counted ones cannot all be checked at the same moment: that a feature
# is missing is only true once nothing more can ask for it, so those are
# checked when the library is about to be built, while the ones that can only
# be broken by adding are checked as the graph is walked.
function(cme_port_rule port kind)
  get_property(rules GLOBAL PROPERTY CME_RULES_${port})
  list(LENGTH rules index)
  set_property(GLOBAL APPEND PROPERTY CME_RULES_${port} "${kind}")
  set_property(GLOBAL PROPERTY CME_RULE_${port}_${index} "${ARGN}")
  set(said "cme_port_rule(${port} ${kind}")
  foreach(item IN LISTS ARGN)
    cme_quote(value "${item}")
    string(APPEND said " \"${value}\"")
  endforeach()
  cme_export_line(${port} "${said})")
endfunction()

# ---- Installing a library, with what it needs said again ----
#
#   cme_install_package(<target> [PACKAGE <name>] [NAMESPACE <ns>::]
#                       [ALIASES <name>...] [EXTRA <cmake code>...])
#
# Installs a library the way a prefix can be found from: the target and its
# C++ module interface units (a consumer compiles its own binary interfaces
# from them), an export of it, a version file, and a <name>Config.cmake --
# so that find_package(<name>) finds it, as <ns><target> and by its own name
# too.
#
# What it links that a port gave it is said again in that file, by the
# port's own name and with the features it was asked for --
# find_dependency(boost_pfr COMPONENTS modules) -- so that a consumer finds
# it again the way this build did: from its provider, or from a prefix. And
# a port's target made in this build -- fetched and compiled here -- is a
# target of this build directory, which install(EXPORT) refuses to export,
# rightly: what would be installed is a library whose dependency exists
# nowhere else. So it is linked in this build only, and put back by the
# config on the installed target: on what it links, and on what its modules
# are compiled with (IMPORTED_CXX_MODULES_LINK_LIBRARIES), which is what a
# consumer's binary interfaces of those modules need -- without it, an
# import of the dependency's module in one of them is not found.
#
# ALIASES: other names the library goes by -- a component's (alef::precis,
# alef_precis) -- made again on the installed target. EXTRA: what else the
# config has to say, said after the targets: a dependency no port gives,
# asked for the way a machine can answer for it (Skia, through pkg-config).
#
# The library's own port, where the project declares one, is installed
# beside it as every declaration a project makes is (CME_EXPORT_PORTS).
function(cme_install_package target)
  cmake_parse_arguments(PARSE_ARGV 1 arg "" "PACKAGE;NAMESPACE" "ALIASES;EXTRA")
  if(NOT arg_PACKAGE)
    set(arg_PACKAGE "${PROJECT_NAME}")
  endif()
  if(NOT DEFINED arg_NAMESPACE)
    set(arg_NAMESPACE "${arg_PACKAGE}::")
  endif()
  include(GNUInstallDirs)
  include(CMakePackageConfigHelpers)
  get_property(ports GLOBAL PROPERTY CME_PORTS)
  get_target_property(links ${target} INTERFACE_LINK_LIBRARIES)
  if(NOT links)
    set(links "")
  endif()
  set(rewritten "")
  set(found "")
  set(put_back "")
  set(renamed_from "")
  set(renamed_to "")
  foreach(link IN LISTS links)
    # Which port gave it, by the targets a port says it makes.
    # Which port gave it, by the targets a port says it makes -- by name, or
    # as the same target under another name (splice for splice::splice).
    set(port "")
    set(link_real "${link}")
    if(TARGET ${link})
      get_target_property(link_aliased ${link} ALIASED_TARGET)
      if(link_aliased)
        set(link_real "${link_aliased}")
      endif()
    endif()
    foreach(candidate IN LISTS ports)
      cme_port_field(targets ${candidate} TARGETS)
      foreach(made IN LISTS targets)
        set(made_real "${made}")
        if(TARGET ${made})
          get_target_property(made_aliased ${made} ALIASED_TARGET)
          if(made_aliased)
            set(made_real "${made_aliased}")
          endif()
        endif()
        if(made STREQUAL link OR made_real STREQUAL link_real)
          set(port "${candidate}")
          break()
        endif()
      endforeach()
      if(port)
        break()
      endif()
    endforeach()
    if(NOT port OR NOT TARGET ${link})
      list(APPEND rewritten "${link}")
      continue()
    endif()
    # Found again by the port's own name, with the features it was asked for.
    cme_port_field(provides ${port} PROVIDES)
    list(GET provides 0 package)
    cme_enabled_features(${port} features)
    cme_port_field(declared ${port} FEATURES)
    set(asked "")
    foreach(feature IN LISTS features)
      if(feature IN_LIST declared)
        list(APPEND asked "${feature}")
      endif()
    endforeach()
    list(REMOVE_DUPLICATES asked)
    set(line "find_dependency(${package}")
    if(asked)
      list(JOIN asked " " asked)
      string(APPEND line " COMPONENTS ${asked}")
    endif()
    string(APPEND line ")\n")
    if(NOT line IN_LIST found)
      list(APPEND found "${line}")
    endif()
    # Made in this build: linked here only, and put back by the config.
    set(real "${link}")
    get_target_property(aliased ${link} ALIASED_TARGET)
    if(aliased)
      set(real "${aliased}")
    endif()
    get_target_property(imported ${real} IMPORTED)
    if(imported)
      # By the name it has where it was found -- an alias of it here
      # (splice for splice::splice) is a name of this build only, which an
      # export cannot name.
      list(APPEND rewritten "${real}")
      if(NOT real STREQUAL link)
        list(APPEND renamed_from "${link}")
        list(APPEND renamed_to "${real}")
      endif()
    else()
      list(APPEND rewritten "$<BUILD_INTERFACE:${link}>")
      list(APPEND put_back "${link}")
    endif()
  endforeach()
  set_property(TARGET ${target} PROPERTY INTERFACE_LINK_LIBRARIES "${rewritten}")
  # And where the target itself links them -- what its own modules are
  # compiled with, which an export says again for a consumer's binary
  # interfaces: in this build only there too. A build interface is this
  # build, so the target still links them.
  get_target_property(own ${target} LINK_LIBRARIES)
  if(own AND (put_back OR renamed_from))
    set(own_rewritten "")
    foreach(link IN LISTS own)
      list(FIND renamed_from "${link}" at)
      if(link IN_LIST put_back)
        list(APPEND own_rewritten "$<BUILD_INTERFACE:${link}>")
      elseif(at GREATER -1)
        list(GET renamed_to ${at} real)
        list(APPEND own_rewritten "${real}")
      else()
        list(APPEND own_rewritten "${link}")
      endif()
    endforeach()
    set_property(TARGET ${target} PROPERTY LINK_LIBRARIES "${own_rewritten}")
  endif()

  get_target_property(module_sets ${target} INTERFACE_CXX_MODULE_SETS)
  set(modules "")
  if(module_sets)
    set(modules FILE_SET CXX_MODULES DESTINATION ${CMAKE_INSTALL_LIBDIR}/${arg_PACKAGE}/modules)
  endif()
  install(TARGETS ${target}
    EXPORT ${arg_PACKAGE}Targets
    ${modules}
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
  set(where ${CMAKE_INSTALL_LIBDIR}/cmake/${arg_PACKAGE})
  if(module_sets)
    install(EXPORT ${arg_PACKAGE}Targets NAMESPACE ${arg_NAMESPACE}
      CXX_MODULES_DIRECTORY modules DESTINATION ${where})
  else()
    install(EXPORT ${arg_PACKAGE}Targets NAMESPACE ${arg_NAMESPACE} DESTINATION ${where})
  endif()

  get_target_property(name ${target} EXPORT_NAME)
  if(NOT name)
    set(name "${target}")
  endif()
  set(installed "${arg_NAMESPACE}${name}")
  set(config "include(CMakeFindDependencyMacro)\n")
  foreach(line IN LISTS found)
    string(APPEND config "${line}")
  endforeach()
  string(APPEND config "include(\"\${CMAKE_CURRENT_LIST_DIR}/${arg_PACKAGE}Targets.cmake\")\n")
  foreach(link IN LISTS put_back)
    string(APPEND config
      "set_property(TARGET ${installed} APPEND PROPERTY INTERFACE_LINK_LIBRARIES ${link})\n"
      "set_property(TARGET ${installed} APPEND PROPERTY IMPORTED_CXX_MODULES_LINK_LIBRARIES ${link})\n")
  endforeach()
  # And by its own name, as the build that made it links it, and by the
  # other names it goes by.
  set(names ${arg_ALIASES})
  if(NOT installed STREQUAL target)
    list(PREPEND names "${target}")
  endif()
  foreach(alias IN LISTS names)
    if(NOT alias STREQUAL installed)
      string(APPEND config
        "if(NOT TARGET ${alias})\n"
        "  add_library(${alias} ALIAS ${installed})\n"
        "endif()\n")
    endif()
  endforeach()
  foreach(line IN LISTS arg_EXTRA)
    string(APPEND config "${line}\n")
  endforeach()
  file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/${arg_PACKAGE}Config.cmake" "${config}")
  set(files "${CMAKE_CURRENT_BINARY_DIR}/${arg_PACKAGE}Config.cmake")
  if(PROJECT_VERSION)
    write_basic_package_version_file("${CMAKE_CURRENT_BINARY_DIR}/${arg_PACKAGE}ConfigVersion.cmake"
      VERSION ${PROJECT_VERSION} COMPATIBILITY SameMinorVersion)
    list(APPEND files "${CMAKE_CURRENT_BINARY_DIR}/${arg_PACKAGE}ConfigVersion.cmake")
  endif()
  install(FILES ${files} DESTINATION ${where})
endfunction()

function(cme_port_field out port field)
  get_property(value GLOBAL PROPERTY CME_PORT_${port}_${field})
  set(${out} "${value}" PARENT_SCOPE)
endfunction()

# What a package must look like once it is there: besides the namespaced
# target other projects link, the plain variables the old Find modules set,
# because a third-party CMakeLists written before imported targets reads
# those and nothing else. Replayed into the scope of every later
# find_package of the same package, not only the first.
#
# A value that is itself a list would come apart in the property it is kept
# in, so it is stored with its separators encoded.
function(cme_export_variable package name value)
  string(REPLACE ";" "@CME@" encoded "${value}")
  set_property(GLOBAL APPEND PROPERTY CME_EXPORT_${package}
    "${name}" "${encoded}")
endfunction()

# Options for a library that is about to be compiled, from the project doing
# the compiling. Set before the find_package that first asks for it, in the
# same file that installs the provider:
#
#   cme_options(flac "WITH_OGG OFF")
#
# They are appended after the port's own, so they win. A package taken from
# the system is taken as it is: nothing here can change how it was built, and
# saying so is better than appearing to.
# Everything a rejected answer said about itself, taken back. The variables
# are handed to the consumer at the end, so what is written here is what it
# reads: an answer that was not taken must leave nothing.
function(cme_forget_exports package)
  set_property(GLOBAL PROPERTY CME_EXPORT_${package} "")
endfunction()

function(cme_options port)
  set(CME_OPTIONS_${port} "${ARGN}" CACHE STRING
    "Extra build options for the ${port} port" FORCE)
endfunction()

# One version of a library, as an archive with a digest of it.
#
#   cme_port_version(skia 153
#     URL "https://.../9d07e5ba.tar.gz"
#     SHA512 9c1682...)
#
# A port that lists versions this way is fetched by download rather than by
# clone, and what arrives is checked. Which also means a version that is not
# listed cannot be conjured: there is no digest for it.
function(cme_port_version port version)
  cmake_parse_arguments(SOURCE "" "URL;SHA512;SHA256" "" ${ARGN})
  if(NOT SOURCE_URL)
    message(FATAL_ERROR "cmake-everywhere: ${port} ${version} has no URL")
  endif()
  if(NOT SOURCE_SHA512 AND NOT SOURCE_SHA256)
    message(FATAL_ERROR
      "cmake-everywhere: ${port} ${version} has no digest. An archive nobody "
      "checked is an archive nobody knows.")
  endif()
  set_property(GLOBAL APPEND PROPERTY CME_PORT_${port}_VERSIONS "${version}")
  set_property(GLOBAL PROPERTY CME_SOURCE_${port}_${version}_URL "${SOURCE_URL}")
  if(SOURCE_SHA512)
    set_property(GLOBAL PROPERTY CME_SOURCE_${port}_${version}_HASH
                 "SHA512=${SOURCE_SHA512}")
  else()
    set_property(GLOBAL PROPERTY CME_SOURCE_${port}_${version}_HASH
                 "SHA256=${SOURCE_SHA256}")
  endif()
endfunction()

# Build a different version of a library than the port pins:
#
#   cme_version(flac 1.5.0)
#
# The port has to say how a version becomes a tag -- GIT_TAG_TEMPLATE, since
# one project tags v1.3.5 and the next tags 1.4.3 -- or there is nothing to
# check out and the request is refused rather than quietly ignored.
function(cme_version port version)
  set(CME_VERSION_${port} "${version}" CACHE STRING
    "Version of the ${port} port to build" FORCE)
endfunction()

# Include directories for a build tree, for the libraries that attach none to
# their targets and expect their install to do it.
#
# BUILD_INTERFACE is not decoration: a plain absolute path inside the build
# tree in INTERFACE_INCLUDE_DIRECTORIES is an error for any target that is
# exported, since that path means nothing on another machine.
function(cme_build_includes target)
  if(NOT TARGET ${target})
    message(FATAL_ERROR "cmake-everywhere: ${target} was not built")
  endif()
  foreach(directory IN LISTS ARGN)
    target_include_directories(${target} PUBLIC
      "$<BUILD_INTERFACE:${directory}>")
  endforeach()
endfunction()

# A library built by a CMake of its own, configured and installed rather than
# added to this build.
#
# Some libraries refuse to be a subdirectory. libjpeg-turbo says so in as many
# words and stops: an upstream build system cannot anticipate every downstream
# one, and it would rather not try. That is a fair position and it needs a
# different mechanism, not an argument.
#
# So the library is configured, built and installed on its own, into the
# store when there is one, and what comes back is an install prefix -- which
# is also why the result survives to the next build for free.
function(cme_build_external port package version entry)
  if(EXISTS "${entry}/complete")
    message(STATUS "cmake-everywhere: ${port} ${version} is already built")
    cme_store_differences("${entry}")
    return()
  endif()
  if(CME_OFFLINE)
    # It would only be reached if the sources are there, but building is a
    # separate question from fetching and this says which one failed.
    message(STATUS "cmake-everywhere: building ${port} ${version} offline")
  endif()

  set(build "${CMAKE_BINARY_DIR}/_cme/${port}")
  set(arguments
    "-S" "${${port}_SOURCE_DIR}" "-B" "${build}" "-G" "${CMAKE_GENERATOR}"
    "-DCMAKE_INSTALL_PREFIX=${entry}"
    "-DCMAKE_INSTALL_LIBDIR=lib"
    "-DCMAKE_POSITION_INDEPENDENT_CODE=ON"
    "-DBUILD_SHARED_LIBS=OFF")
  # Everything that decides what the objects are has to reach the other
  # invocation, or it is a different library to the one this build wanted.
  foreach(name CMAKE_TOOLCHAIN_FILE CMAKE_BUILD_TYPE CMAKE_C_COMPILER
               CMAKE_CXX_COMPILER CMAKE_C_FLAGS CMAKE_CXX_FLAGS CMAKE_SYSROOT
               CMAKE_MAKE_PROGRAM CMAKE_PREFIX_PATH CMAKE_CXX_STANDARD
               CMAKE_INTERPROCEDURAL_OPTIMIZATION)
    if(${name})
      list(APPEND arguments "-D${name}=${${name}}")
    endif()
  endforeach()
  if(NOT CME_COMPILER_CACHE STREQUAL "OFF")
    list(APPEND arguments
      "-DCMAKE_C_COMPILER_LAUNCHER=${CME_COMPILER_CACHE}"
      "-DCMAKE_CXX_COMPILER_LAUNCHER=${CME_COMPILER_CACHE}")
  endif()
  cme_enabled_features(${port} features)
  cme_port_field(options ${port} OPTIONS)
  foreach(feature IN LISTS features)
    cme_feature_field(extra ${port} ${feature} OPTIONS)
    list(APPEND options ${extra})
  endforeach()
  list(APPEND options ${CME_OPTIONS_${port}})
  foreach(option IN LISTS options)
    string(REGEX REPLACE "^([^ ]+) +(.*)$" "\\1" name "${option}")
    string(REGEX REPLACE "^([^ ]+) +(.*)$" "\\2" value "${option}")
    list(APPEND arguments "-D${name}=${value}")
  endforeach()

  message(STATUS "cmake-everywhere: building ${port} ${version} on its own")
  execute_process(COMMAND ${CMAKE_COMMAND} ${arguments}
                  RESULT_VARIABLE code OUTPUT_VARIABLE output
                  ERROR_VARIABLE output)
  if(NOT code EQUAL 0)
    message(FATAL_ERROR
      "cmake-everywhere: configuring ${port} on its own failed\n${output}")
  endif()
  execute_process(
    COMMAND ${CMAKE_COMMAND} --build "${build}" --parallel --target install
    RESULT_VARIABLE code OUTPUT_VARIABLE output ERROR_VARIABLE output)
  if(NOT code EQUAL 0)
    message(FATAL_ERROR
      "cmake-everywhere: building ${port} on its own failed\n${output}")
  endif()

  cme_environment_pairs(pairs)
  list(JOIN pairs "\n" recorded)
  file(WRITE "${entry}/environment.txt" "${recorded}\n")
  file(TOUCH "${entry}/complete")
  cme_note_decision("${port}" "built alone" "${version}")
endfunction()

# A library that was installed somewhere, as a target.
function(cme_installed_library alias prefix library)
  if(TARGET ${alias})
    return()
  endif()
  file(GLOB found "${prefix}/lib/${library}" "${prefix}/lib64/${library}"
                  "${prefix}/lib/*/${library}")
  if(NOT found)
    message(FATAL_ERROR
      "cmake-everywhere: ${library} is not in ${prefix} after installing it")
  endif()
  list(GET found 0 found)
  add_library(${alias} STATIC IMPORTED GLOBAL)
  set_target_properties(${alias} PROPERTIES
    IMPORTED_LOCATION "${found}"
    INTERFACE_INCLUDE_DIRECTORIES "${prefix}/include")
endfunction()

# ------------------------------------------------------------------ store

# Whether a target was made by this port, and so has to be kept, or comes
# from somewhere else and only has to be named.
#
# Two shapes of port produce targets two ways. A GN project is imported under
# names that begin with the port; a CMake project is added as a subdirectory,
# and its targets are the ones whose source directory is inside its checkout.
# Whether a target belongs to the library being kept.
#
# The port's source directory is the answer, and it used to be read from
# ${<port>_SOURCE_DIR} -- a variable CPM sets in the scope that called it,
# which is not this one. Empty, the test fell through and every target the
# library links looked like somebody else's: openal-soft's own bundled fmt
# was written into the entry as alsoft::fmt, and a build reading that entry
# was told to link a target nothing defines.
#
# So the root is passed in, taken from the target actually being kept.
function(cme_store_owns out port target root)
  set(${out} FALSE PARENT_SCOPE)
  # Through an alias to the target it names. A library links what its author
  # called it -- openal-soft links alsoft::fmt, which is an alias for a
  # static library in its own tree -- and an alias answers for almost no
  # property, SOURCE_DIR among them. Read as it stands, an alias therefore
  # belongs to nobody, and the entry ends up naming a target that will not
  # exist when it is read back: "the link interface of OpenAL::OpenAL
  # contains alsoft::fmt, but the target was not found".
  get_target_property(aliased ${target} ALIASED_TARGET)
  if(aliased)
    set(target "${aliased}")
  endif()
  # Whose target this is, asked of the registry before it is asked of where
  # the target was created.
  #
  # A port answered from the store or from the machine defines an imported
  # target, and an imported target is created wherever the build happened to
  # be reading at the time: x264, answered while ffmpeg was being configured,
  # has ffmpeg's own directory as its source directory. Read by the
  # directory it was made in, it was one of ffmpeg's own archives -- and was
  # kept under the name it was written as, which is a file nothing ever
  # wrote: lib/libx264::x264.a, in a link interface, reported at generate
  # time by a file whose name is a hash.
  get_property(cme_all_ports GLOBAL PROPERTY CME_PORTS)
  foreach(other IN LISTS cme_all_ports)
    if(other STREQUAL port)
      continue()
    endif()
    cme_port_field(theirs ${other} TARGETS)
    if("${target}" IN_LIST theirs)
      return()
    endif()
  endforeach()
  if(target MATCHES "^${port}_")
    set(${out} TRUE PARENT_SCOPE)
    return()
  endif()
  get_target_property(where ${target} SOURCE_DIR)
  if(where AND root AND where MATCHES "^${root}")
    set(${out} TRUE PARENT_SCOPE)
    return()
  endif()
  if(where AND ${port}_SOURCE_DIR AND
     where MATCHES "^${${port}_SOURCE_DIR}")
    set(${out} TRUE PARENT_SCOPE)
  endif()
endfunction()

# Everything an exported target actually needs, by walking what it links.
#
# A static library does not contain the other static libraries it links, and
# an interface library contains nothing at all. Keeping only the archive with
# the name on it keeps a piece, and the entry then fails either with a target
# that is not there or, later and worse, with undefined symbols.
#
# Object libraries are not collected: their objects are already inside the
# archive of whatever linked them.
function(cme_store_flatten port target out_archives out_links)
  set(archives "${${out_archives}}")
  set(links "${${out_links}}")
  # Where this library's own targets live, which is where the one being kept
  # lives. Anything under it is part of the library.
  get_target_property(root ${target} SOURCE_DIR)
  if(NOT root)
    set(root "")
  endif()
  get_target_property(public_linked ${target} INTERFACE_LINK_LIBRARIES)
  get_target_property(private_linked ${target} LINK_LIBRARIES)
  foreach(name public_linked private_linked)
    if("${${name}}" STREQUAL "${name}-NOTFOUND")
      set(${name} "")
    endif()
  endforeach()
  foreach(item IN LISTS public_linked private_linked)
    # Generator expressions that wrap a name rather than say anything about
    # it. openal-soft links $<BUILD_INTERFACE:alsoft::fmt>, and an entry that
    # copied the whole expression wrote a link interface that evaluates, in
    # the build that reads the entry, to a target nobody there ever made:
    # "the link interface of OpenAL::OpenAL contains alsoft::fmt, but the
    # target was not found". Unwrapped, it is a name this can ask whose it
    # is -- and it is the port's own, so it is kept rather than named.
    #
    # In a loop, because they nest: openal-soft links its bundled fmt as
    # $<BUILD_LOCAL_INTERFACE:alsoft::fmt>, which CMake keeps privately as
    # $<LINK_ONLY:$<BUILD_LOCAL_INTERFACE:alsoft::fmt>>.
    #
    # BUILD_LOCAL_INTERFACE says the link is for this build system only and
    # is not exported -- which is true of an installed copy and not of one
    # kept here: a static archive does not contain what it links, so the
    # entry needs fmt's archive beside OpenAL's. Left wrapped, the name was
    # written into the entry as it stood and the next build stopped on a
    # link interface containing alsoft::fmt, a target only the build that
    # made the entry ever had.
    set(before "")
    while(NOT before STREQUAL item)
      set(before "${item}")
      string(REGEX REPLACE "^\\$<LINK_ONLY:(.*)>$" "\\1" item "${item}")
      string(REGEX REPLACE "^\\$<BUILD_INTERFACE:(.*)>$" "\\1" item "${item}")
      string(REGEX REPLACE "^\\$<BUILD_LOCAL_INTERFACE:(.*)>$" "\\1" item "${item}")
    endwhile()
    # And what is only for an installed copy is for nobody here: nothing of
    # a port is installed, and the entry is read from where it lies.
    if(item MATCHES "^\\$<INSTALL_INTERFACE:")
      continue()
    endif()
    if(NOT item)
      continue()
    endif()
    if(NOT TARGET ${item})
      if(NOT item IN_LIST links)
        list(APPEND links "${item}")
      endif()
      continue()
    endif()
    # An alias is resolved to ask whose target this is, and the name that
    # goes into the entry is the one that was written here.
    #
    # They are not the same name and only one of them is any use to whoever
    # reads the entry: skiff-widgets links skiff::skiff, whose target is
    # called skiff, and an entry that says "skiff" says a bare name -- which
    # is not a namespaced target, so nothing looks for the package that
    # would define it, and a module library it should have brought along is
    # simply absent.
    set(written "${item}")
    get_target_property(aliased ${item} ALIASED_TARGET)
    if(aliased)
      set(item "${aliased}")
    endif()
    cme_store_owns(mine ${port} ${item} "${root}")
    if(NOT mine)
      # Another library in the registry, or something the consumer has.
      # Named rather than kept, and resolved again by whoever reads this.
      if(NOT written IN_LIST links)
        list(APPEND links "${written}")
      endif()
      continue()
    endif()
    if(item IN_LIST archives)
      continue()
    endif()
    get_target_property(kind ${item} TYPE)
    if(kind STREQUAL "STATIC_LIBRARY")
      list(APPEND archives "${item}")
    endif()
    if(kind STREQUAL "STATIC_LIBRARY" OR kind STREQUAL "OBJECT_LIBRARY"
       OR kind STREQUAL "INTERFACE_LIBRARY")
      set(${out_archives} "${archives}" PARENT_SCOPE)
      set(${out_links} "${links}" PARENT_SCOPE)
      cme_store_flatten(${port} ${item} ${out_archives} ${out_links})
      set(archives "${${out_archives}}")
      set(links "${${out_links}}")
    endif()
  endforeach()
  set(${out_archives} "${archives}" PARENT_SCOPE)
  set(${out_links} "${links}" PARENT_SCOPE)
endfunction()

# An include directory that is inside this build is a directory the next
# build will not have: it is where a library's configure step wrote the
# header it generated -- zconf.h, pnglibconf.h. The headers are copied beside
# the archives and the path is rewritten to point there.
#
# Only what exists now is copied. A header a library generates while building
# rather than while configuring is not here yet, and a port whose library
# does that cannot be kept this way; it says so rather than keeping half.
function(cme_store_keep_headers out ok port entry directories)
  set(result "")
  set(${ok} TRUE PARENT_SCOPE)
  # Across both calls for one entry, because they write into the same
  # directory: two calls each starting at zero would put two different
  # include directories into generated/0 and mix them.
  get_property(index GLOBAL PROPERTY CME_STORE_INDEX_${port})
  if(NOT index)
    set(index 0)
  endif()
  foreach(directory IN LISTS directories)
    string(REGEX REPLACE "^\\$<BUILD_INTERFACE:(.*)>$" "\\1" directory
           "${directory}")
    # What a library says about where its headers will be once it is
    # installed is about an install that is not going to happen: nothing
    # here installs a dependency. Kept as it stands, that path is checked on
    # the way back in, is never there, and the entry is rebuilt every time
    # -- which is how freetype and libpng were stored and never used.
    if(directory MATCHES "^\\$<INSTALL_INTERFACE:")
      continue()
    endif()
    if(NOT directory MATCHES "^${CMAKE_BINARY_DIR}" AND NOT CME_STORE_PORTABLE)
      list(APPEND result "${directory}")
      continue()
    endif()
    set(inside FALSE)
    if(directory MATCHES "^${CMAKE_BINARY_DIR}")
      set(inside TRUE)
    endif()
    set(later FALSE)
    if(NOT IS_DIRECTORY "${directory}")
      if(NOT inside)
        # Not a directory to copy: a generator expression this cannot read,
        # or a path that is already gone. Kept as it stands, and checked when
        # the entry is read.
        list(APPEND result "${directory}")
        continue()
      endif()
      set(later TRUE)
    else()
      file(GLOB_RECURSE headers "${directory}/*")
      if(NOT headers AND inside)
        set(later TRUE)
      endif()
    endif()
    if(later)
      # The library writes its headers while it builds rather than while it
      # configures -- libsndfile makes its include directory, mpg123 fills
      # one -- so there is nothing to copy at this moment and there will be
      # something to copy at the next one. The copy is put where the archives
      # are copied, which is after the build.
      #
      # Recording the path instead, which is what happened before, keeps an
      # entry that names a directory inside a build tree: true on the machine
      # that wrote it and gone by the next build, so the entry is a miss
      # every time and the library is rebuilt every time while a new copy of
      # it is written into the store.
      set_property(GLOBAL APPEND PROPERTY CME_STORE_LATE_${port}
                   "${directory}" "${entry}/generated/${index}")
      list(APPEND result "\${CMAKE_CURRENT_LIST_DIR}/generated/${index}")
      math(EXPR index "${index} + 1")
      set_property(GLOBAL PROPERTY CME_STORE_INDEX_${port} "${index}")
      continue()
    endif()
    # All of it, rather than the extensions somebody thought of.
    #
    # An include directory is a directory of things a compiler may be told to
    # include, and what those are called is the library's business: Boost
    # writes .ipp beside .hpp, libstdc++ writes .tcc, and the C++ standard
    # library headers have no extension at all. A list of patterns here is a
    # list of the ways this has been wrong so far -- .ipp was the first, and
    # it failed as a missing file in a copy that looked complete.
    #
    # Module interface units come with it, which is what a consumer's build
    # needs to make its own BMI. A binary module interface is not kept and
    # could not be: CMake can install one and nothing consumes it, and
    # reusing one is left to a future that needs help from compilers.
    set(kept "${entry}/generated/${index}")
    cme_store_copy("${directory}" "${kept}")
    list(APPEND result "\${CMAKE_CURRENT_LIST_DIR}/generated/${index}")
    math(EXPR index "${index} + 1")
    set_property(GLOBAL PROPERTY CME_STORE_INDEX_${port} "${index}")
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# What a built library looks like in the store: its archives, and a file
# saying what it is. Written while the real targets exist, because that is
# when what to say is known. The archives are copied when the build has made
# them and the stamp is written last, so an interrupted build leaves an entry
# that is ignored rather than one that is half true.
function(cme_store_write port package entry)
  cme_port_targets(aliases ${port})
  if(NOT aliases)
    message(STATUS
      "cmake-everywhere: ${port} is not kept: it does not say what it produces")
    return()
  endif()
  # Filled under a name nobody reads and moved into place in one step at the
  # end. A reader cannot tell a directory being written from a finished one,
  # and a rename is the only way to say "now".
  set_property(GLOBAL PROPERTY CME_STORE_LATE_${port} "")
  set_property(GLOBAL PROPERTY CME_STORE_INDEX_${port} 0)
  string(RANDOM LENGTH 8 ALPHABET "abcdefghijklmnopqrstuvwxyz0123456789" tag)
  get_filename_component(parent "${entry}" DIRECTORY)
  get_filename_component(leaf "${entry}" NAME)
  set(building "${parent}/.building-${leaf}-${tag}")
  file(REMOVE_RECURSE "${building}")
  file(MAKE_DIRECTORY "${building}/lib")
  set(text "# Written by cmake-everywhere. Do not edit; the name is a hash.\n")
  # An entry keeps the headers a library wrote while configuring, and points
  # at the ones that were already in its source tree rather than copying
  # them. That is cheap and it is true on the machine that built it -- and a
  # store handed to another machine, or to another job, may not have those
  # sources. So the entry says which directories it is relying on, and checks
  # them before it defines anything: a missing one is a miss, and a miss is a
  # rebuild rather than an imported target pointing into nothing.
  set(outside "")
  set(main "")
  set(everything "")
  foreach(alias IN LISTS aliases)
    if(NOT TARGET ${alias})
      message(STATUS
        "cmake-everywhere: ${port} is not kept: it says it produces ${alias} "
        "and that is not a target")
      file(REMOVE_RECURSE "${building}")
      return()
    endif()
    get_target_property(target ${alias} ALIASED_TARGET)
    if(NOT target)
      set(target "${alias}")
    endif()
    get_target_property(kind ${target} TYPE)
    if(NOT kind STREQUAL "STATIC_LIBRARY")
      # Only an archive can be kept and used again. Anything else -- an
      # interface library, a shared object -- is left to be built.
      message(STATUS
        "cmake-everywhere: ${port} is not kept: ${alias} is a ${kind}")
      file(REMOVE_RECURSE "${building}")
      return()
    endif()
    if(NOT main)
      set(main "${target}")
    endif()

    get_target_property(includes ${target} INTERFACE_INCLUDE_DIRECTORIES)
    get_target_property(defines ${target} INTERFACE_COMPILE_DEFINITIONS)
    get_target_property(options ${target} INTERFACE_COMPILE_OPTIONS)
    foreach(name includes defines options)
      if("${${name}}" STREQUAL "${name}-NOTFOUND")
        set(${name} "")
      endif()
    endforeach()
    cme_store_keep_headers(includes kept ${port} "${building}" "${includes}")
    if(NOT kept)
      file(REMOVE_RECURSE "${building}")
      return()
    endif()
    foreach(directory IN LISTS includes)
      if(NOT directory MATCHES "^\\\${CMAKE_CURRENT_LIST_DIR}")
        list(APPEND outside "${directory}")
      endif()
    endforeach()

    set(archives "${target}")
    set(links "")
    cme_store_flatten(${port} ${target} archives links)

    # What the archives beside it say about themselves.
    #
    # An archive that is part of this library is kept next to the main one and
    # named in the entry by its path, so nothing of its target survives it.
    # Where the library's headers hang off one of those rather than off the
    # target that was asked for, the entry offered something that could be
    # linked and not compiled against -- googletest is exactly that: the
    # target a test links is gtest_main, and every header it includes belongs
    # to gtest, which gtest_main links. What was kept then was an archive with
    # no include directories at all, and the build that read it failed on a
    # missing gtest/gtest.h with nothing to say where the copy came from.
    foreach(other IN LISTS archives)
      if(other STREQUAL target)
        continue()
      endif()
      get_target_property(other_includes ${other} INTERFACE_INCLUDE_DIRECTORIES)
      get_target_property(other_defines ${other} INTERFACE_COMPILE_DEFINITIONS)
      get_target_property(other_options ${other} INTERFACE_COMPILE_OPTIONS)
      foreach(name other_includes other_defines other_options)
        if("${${name}}" STREQUAL "${name}-NOTFOUND")
          set(${name} "")
        endif()
      endforeach()
      cme_store_keep_headers(other_includes kept ${port} "${building}"
                             "${other_includes}")
      if(NOT kept)
        file(REMOVE_RECURSE "${building}")
        return()
      endif()
      foreach(directory IN LISTS other_includes)
        if(NOT directory IN_LIST includes)
          list(APPEND includes "${directory}")
          if(NOT directory MATCHES "^\\\${CMAKE_CURRENT_LIST_DIR}")
            list(APPEND outside "${directory}")
          endif()
        endif()
      endforeach()
      foreach(define IN LISTS other_defines)
        if(NOT define IN_LIST defines)
          list(APPEND defines "${define}")
        endif()
      endforeach()
      foreach(option IN LISTS other_options)
        if(NOT option IN_LIST options)
          list(APPEND options "${option}")
        endif()
      endforeach()
    endforeach()
    set(rest "")
    foreach(archive IN LISTS archives)
      if(NOT archive STREQUAL target)
        list(APPEND rest "\${CMAKE_CURRENT_LIST_DIR}/lib/lib${archive}.a")
      endif()
    endforeach()
    list(APPEND rest ${links})
    list(JOIN rest ";" rest)
    list(JOIN includes ";" includes)
    list(JOIN defines ";" defines)
    list(JOIN options ";" options)

    # A name that is somebody else's target has to be somebody else's target
    # again when this is read back. The entry says which package makes it and
    # asks for it -- through the provider, so another port in the registry is
    # built or found, and something the consumer's CMake knows about, like
    # Threads::Threads, is found by its own find module.
    #
    # Without this the entry sets a link interface naming a target that does
    # not exist, and the failure is at generate time in a file whose name is
    # a hash, about a target the project never mentioned.
    foreach(item IN LISTS rest)
      if(NOT item MATCHES "^([A-Za-z0-9_.+-]+)::")
        continue()
      endif()
      string(APPEND text
        "if(NOT TARGET ${item})\n"
        "  find_package(${CMAKE_MATCH_1} QUIET)\n"
        "endif()\n"
        "if(NOT TARGET ${item})\n"
        "  message(FATAL_ERROR\n"
        "    \"cmake-everywhere: ${port} was built against ${item}, and this "
        "build has no target by that name. find_package(${CMAKE_MATCH_1}) "
        "did not make one.\")\n"
        "endif()\n")
    endforeach()

    string(APPEND text
      "add_library(${alias} STATIC IMPORTED GLOBAL)\n"
      "set_target_properties(${alias} PROPERTIES\n"
      "  IMPORTED_LOCATION \"\${CMAKE_CURRENT_LIST_DIR}/lib/lib${target}.a\"\n"
      "  INTERFACE_INCLUDE_DIRECTORIES \"${includes}\"\n"
      "  INTERFACE_LINK_LIBRARIES \"${rest}\"\n"
      "  INTERFACE_COMPILE_OPTIONS \"${options}\"\n"
      "  INTERFACE_COMPILE_DEFINITIONS \"${defines}\")\n")

    # The module interface units, which are sources and stay sources.
    #
    # A module library is two things at once. Its implementation units are
    # compiled into the archive and nobody outside ever needs them again --
    # that is what the store was already keeping. Its interface units are
    # what a consumer compiles its own binary module interface from, because
    # a BMI belongs to one compiler and one set of flags and cannot be
    # shipped. Keeping only the archive gave an entry that linked and could
    # not be imported: "module 'skia' not found".
    #
    # So they are copied in beside it, and the entry offers them the way an
    # installed module library does -- an interface file set on the imported
    # target, which is what install(EXPORT CXX_MODULES_DIRECTORY) writes too.
    # Only the sets a consumer can import.
    #
    # CXX_MODULE_SETS is every module file set a target has, private ones
    # included, and a private one is an implementation detail: its units are
    # compiled into the archive and nobody outside ever names them.
    # openal-soft has three of those -- gsl, a window function, a phase
    # shifter -- and copying them into the entry made every consumer compile
    # them, against include directories that are openal-soft's own and are
    # not in the entry: "'gsl/gsl' file not found", in a library whose
    # interface is C headers.
    #
    # Of every archive in the entry and not only the one that was asked for.
    # The archives beside it are part of the same library and are named in the
    # entry by their paths, so a module that belongs to one of them has nothing
    # left to be offered by: googletest is that -- a test links gtest_main, and
    # gtest.cppm belongs to gtest, which gtest_main links. The entry then
    # linked and could not be imported, "module 'gtest' not found", which is
    # the same loss as the include directories and for the same reason.
    set(module_files "")
    set(module_from "")
    foreach(one IN LISTS archives)
      get_target_property(module_sets ${one} INTERFACE_CXX_MODULE_SETS)
      if(NOT module_sets)
        continue()
      endif()
      foreach(set_name IN LISTS module_sets)
        if(set_name STREQUAL "")
          get_target_property(files ${one} CXX_MODULE_SET)
        else()
          get_target_property(files ${one} CXX_MODULE_SET_${set_name})
        endif()
        if(files)
          list(APPEND module_files ${files})
          list(APPEND module_from "${one}")
        endif()
      endforeach()
    endforeach()
    if(module_files)
      list(REMOVE_DUPLICATES module_files)
      set(listed "")
      set(module_directories "")
      foreach(file IN LISTS module_files)
        get_filename_component(leaf "${file}" NAME)
        # Under the directory it was in, so that two partitions with the same
        # file name in different directories stay two files.
        get_filename_component(from "${file}" DIRECTORY)
        get_filename_component(where "${from}" NAME)
        file(COPY "${file}" DESTINATION "${building}/modules/${where}")
        list(APPEND listed
             "\${CMAKE_CURRENT_LIST_DIR}/modules/${where}/${leaf}")
        # And the headers that lie beside it.
        #
        # A module interface unit is not always only an interface: a library
        # may compile its own sources as units of a module, and those include
        # the headers of the directory they came from. googletest's fork does
        # -- src/gtest.cc is a unit and includes src/gtest-internal-inl.h --
        # and an entry that kept the units without them offered modules that
        # could not even be scanned: a header not found, under a directory
        # named by a hash.
        #
        # They go beside the units, under the same directory name, so an
        # include written the way the library writes it -- "src/…" -- resolves
        # against the entry's own module root. That root is offered to whoever
        # compiles the units, which is a target CMake makes for the consumer,
        # and it is the only way to reach it: nothing in the entry names those
        # headers, and nothing else needs them.
        if(NOT "${from}" IN_LIST module_directories)
          list(APPEND module_directories "${from}")
          file(GLOB beside "${from}/*.h" "${from}/*.hh" "${from}/*.hpp"
               "${from}/*.inc" "${from}/*.ipp" "${from}/*.tcc")
          if(beside)
            file(COPY ${beside} DESTINATION "${building}/modules/${where}")
          endif()
        endif()
      endforeach()
      list(JOIN listed "\"\n    \"" spelled)
      # The standard those units are written in. CMake compiles them in a
      # target of its own when a consumer imports them, and that target takes
      # what this one says: without it, "has C++ sources that use modules,
      # but does not include cxx_std_20 among its target_compile_features; no
      # C++ standard found".
      set(standard "")
      foreach(one IN LISTS module_from)
        get_target_property(standard ${one} CXX_STANDARD)
        if(standard)
          break()
        endif()
      endforeach()
      if(NOT standard)
        get_target_property(standard ${target} CXX_STANDARD)
      endif()
      if(NOT standard)
        set(standard 23)
      endif()
      string(APPEND text
        "target_compile_features(${alias} INTERFACE cxx_std_${standard})\n"
        "set_property(TARGET ${alias} APPEND PROPERTY\n"
        "  INTERFACE_INCLUDE_DIRECTORIES \"\${CMAKE_CURRENT_LIST_DIR}/modules\")\n")
      # And whether those units say `import std`. CMake compiles them in a
      # target of its own, and that target has to be told -- otherwise the
      # first line of the first interface unit is a module it cannot find,
      # in a build that has the standard library module right there.
      set(module_std "")
      foreach(one IN LISTS module_from)
        get_target_property(module_std ${one} CXX_MODULE_STD)
        if(module_std)
          break()
        endif()
      endforeach()
      if(NOT module_std)
        get_target_property(module_std ${target} CXX_MODULE_STD)
      endif()
      if(NOT module_std)
        set(module_std "${CMAKE_CXX_MODULE_STD}")
      endif()
      if(module_std)
        string(APPEND text
          "set_property(TARGET ${alias} PROPERTY CXX_MODULE_STD ON)\n")
      endif()

      # What those units are compiled with, which is not what a consumer of
      # the library is compiled with.
      #
      # CMake compiles an imported library's interface units in a target of
      # its own, and that target reads its own properties: this is the set
      # cmExportFileGenerator writes for an installed module library --
      # IMPORTED_CXX_MODULES_INCLUDE_DIRECTORIES and the rest. Setting only
      # the INTERFACE_ properties describes the consumer and says nothing
      # about the compile that has to happen first, which is why an entry
      # written that way failed on `import std` and then, once told about
      # that, on the library's own module.
      # Which dialect, not only which standard.
      #
      # cxx_std_23 means gnu++23 or c++23 depending on a property the
      # synthesized target does not inherit, and a module compiled in one
      # cannot read a module compiled in the other: "GNU extensions was
      # disabled in precompiled file std.pcm but is currently enabled". So
      # when this build has them off, the entry says so in the flags, where
      # nothing can default it back on.
      get_target_property(extensions ${target} CXX_EXTENSIONS)
      if(extensions STREQUAL "extensions-NOTFOUND")
        set(extensions "${CMAKE_CXX_EXTENSIONS}")
      endif()
      set(module_options "${options}")
      if(NOT extensions)
        list(APPEND module_options "-std=c++${standard}")
      endif()
      list(JOIN module_options ";" module_options)
      string(APPEND text
        "set_target_properties(${alias} PROPERTIES\n"
        "  IMPORTED_CXX_MODULES_INCLUDE_DIRECTORIES \"${includes}\"\n"
        "  IMPORTED_CXX_MODULES_COMPILE_DEFINITIONS \"${defines}\"\n"
        "  IMPORTED_CXX_MODULES_COMPILE_OPTIONS \"${module_options}\"\n"
        "  IMPORTED_CXX_MODULES_COMPILE_FEATURES \"cxx_std_${standard}\"\n"
        "  IMPORTED_CXX_MODULES_LINK_LIBRARIES \"${rest}\")\n")
      string(APPEND text
        "target_sources(${alias} INTERFACE\n"
        "  FILE_SET cme_modules TYPE CXX_MODULES\n"
        "  BASE_DIRS \"\${CMAKE_CURRENT_LIST_DIR}/modules\"\n"
        "  FILES\n    \"${spelled}\")\n")
    endif()

    # And the name the library calls itself, once the target it points at
    # exists. Boost.Filesystem puts $<TARGET_PROPERTY:boost_filesystem,TYPE>
    # in its own compile definitions, and on a hit that target does not
    # exist: only the namespaced name does, which is the one a consumer
    # writes and not the one the library wrote about itself.
    if(NOT target STREQUAL alias)
      string(APPEND text
        "if(NOT TARGET ${target})\n"
        "  add_library(${target} ALIAS ${alias})\n"
        "endif()\n")
    endif()

    list(APPEND everything ${archives})
  endforeach()

  # The variables a consumer reads are part of what the library is, and the
  # adapter that made them will not run next time.
  get_property(exported GLOBAL PROPERTY CME_EXPORT_${package})
  string(APPEND text "\nset(CME_STORED_EXPORT \"\")\n")
  while(exported)
    list(POP_FRONT exported name value)
    string(REPLACE "@CME@" ";" value "${value}")
    cme_store_keep_headers(value kept ${port} "${building}" "${value}")
    if(NOT kept)
      file(REMOVE_RECURSE "${building}")
      return()
    endif()
    list(JOIN value ";" value)
    string(REPLACE ";" "@CME@" value "${value}")
    string(APPEND text
      "list(APPEND CME_STORED_EXPORT \"${name}\" \"${value}\")\n")
  endwhile()
  string(APPEND text
    "set_property(GLOBAL PROPERTY CME_EXPORT_${package} \"\${CME_STORED_EXPORT}\")\n")

  if(outside)
    list(REMOVE_DUPLICATES outside)
    set(guard "")
    foreach(directory IN LISTS outside)
      string(APPEND guard
        "if(NOT EXISTS \"${directory}\")\n"
        "  message(STATUS\n"
        "    \"cmake-everywhere: ${port} was kept beside ${directory}, and "
        "that is not here now\")\n"
        "  set(CME_STORE_INCOMPLETE TRUE)\n"
        "  return()\n"
        "endif()\n")
    endforeach()
    set(text "${guard}${text}")
  endif()

  # A target of our own rather than a step after theirs: a POST_BUILD command
  # may only be attached to a target created in the same directory, and a
  # library added as a subdirectory is not.
  #
  # The copying is one command list ending in the stamp, so the stamp cannot
  # appear before the archives it claims are there.
  set(keeping "")
  if(everything)
    list(REMOVE_DUPLICATES everything)
  endif()
  foreach(archive IN LISTS everything)
    list(APPEND keeping COMMAND ${CMAKE_COMMAND} -E copy_if_different
         "$<TARGET_FILE:${archive}>" "${building}/lib/lib${archive}.a")
  endforeach()
  # The headers that did not exist when this entry was described. If one of
  # them is still not there after the build, the entry is not published: the
  # script says so and leaves a mark that store-finish reads.
  get_property(late GLOBAL PROPERTY CME_STORE_LATE_${port})
  while(late)
    list(POP_FRONT late from to)
    list(APPEND keeping COMMAND ${CMAKE_COMMAND} "-Dfrom=${from}" "-Dto=${to}"
         -P "${CME_DIR}/cmake/store-headers.cmake")
  endwhile()
  # Not ALL, and not because it should not run.
  #
  # ALL means "part of the default build of the directory this is created
  # in", and a port is added with EXCLUDE_FROM_ALL -- so for a library found
  # while another library was being configured, this target was created in
  # that library's directory and was never in anything's default build. It
  # was made, described, and never run: mpg123, which libsndfile asks for,
  # was rebuilt from source in every build while its entry was announced in
  # every configure.
  #
  # The one that is in the default build is made at the top level, where
  # cme_finish runs, and everything kept hangs off it.
  add_custom_target(cme_store_${port}
    ${keeping}
    COMMAND ${CMAKE_COMMAND} "-Dfrom=${building}" "-Dto=${entry}"
            -P "${CME_DIR}/cmake/store-finish.cmake"
    COMMENT "cmake-everywhere: keeping ${port} in the store"
    VERBATIM)
  add_dependencies(cme_store_${port} ${everything})
  set_property(GLOBAL APPEND PROPERTY CME_STORE_TARGETS cme_store_${port})
  file(WRITE "${building}/use.cmake" "${text}")
  list(LENGTH everything count)
  message(STATUS
    "cmake-everywhere: ${port} will be kept as ${entry} (${count} archive(s))")
  cme_environment_pairs(pairs)
  list(JOIN pairs "\n" recorded)
  file(WRITE "${building}/environment.txt" "${recorded}\n")
endfunction()

# Headers under a name they are not under in the source tree.
#
# A library's include directory in its own checkout and the same directory
# once it is installed are often not the same shape. Opus keeps its headers
# flat, at include/opus.h, and everything that consumes an installed Opus
# writes <opus/opus.h>. Skia includes itself by a path that says nothing
# about whose headers they are.
#
# Rather than copy or rewrite anything, the directory is offered a second
# time under the name consumers use, as a link, and the directory holding
# that link is what goes on the interface. Both spellings then work and the
# checkout is untouched.
function(cme_header_prefix out name directory)
  # One root per directory offered, holding every name that directory is
  # offered under.
  #
  # Not keyed by the name: the first caller to ask for a name kept it and
  # every later one was handed somebody else's headers -- silently, because a
  # symbolic link that already exists looks like the one that was wanted.
  # With Skia installed, "include" and "skia" pointed at two different Skias,
  # one 146 and one 153, and a compile walked between them until it reached a
  # header that had moved: include/private/SkAssert.h in one, private/base in
  # the other.
  #
  # Not keyed by the pair either, which is what replaced that and broke basu.
  # basu offers one directory under two names, because the three libraries
  # that implement sd-bus disagree about which one their header goes under; a
  # root per pair gave it two roots, the port put one of them on the include
  # path, and <basu/sd-bus.h> was not found in the root that holds systemd.
  string(SHA256 key "${directory}")
  string(SUBSTRING "${key}" 0 12 key)
  set(root "${CMAKE_BINARY_DIR}/cme-include/${key}")
  file(MAKE_DIRECTORY "${root}")
  if(NOT EXISTS "${root}/${name}")
    file(CREATE_LINK "${directory}" "${root}/${name}" SYMBOLIC RESULT status)
    if(NOT status STREQUAL "0")
      message(FATAL_ERROR
        "cmake-everywhere: cannot offer ${directory} as ${name}: ${status}")
    endif()
  endif()
  set(${out} "${root}" PARENT_SCOPE)
endfunction()

# An alias so that whatever the upstream calls its target -- zlibstatic,
# png_static, FLAC -- can be linked under the name its consumers expect.
function(cme_alias alias target)
  if(TARGET ${alias})
    return()
  endif()
  if(NOT TARGET ${target})
    message(FATAL_ERROR
      "cmake-everywhere: ${target} was not built, so ${alias} cannot exist")
  endif()
  # An executable is aliased with add_executable and a library with
  # add_library, and using the wrong one is an error rather than a
  # conversion. A port can produce either: wayland's scanner is a program
  # its consumers run to generate their own protocol bindings.
  get_target_property(kind ${target} TYPE)
  if(kind STREQUAL "EXECUTABLE")
    add_executable(${alias} ALIAS ${target})
    return()
  endif()
  add_library(${alias} ALIAS ${target})
endfunction()

function(cme_include_ports where origin)
  # port.cmake first, and then what projects that need this library left
  # beside it: the record of the copy installed here is the first word about
  # it, and a declaration by somebody who needs it only fills in what the
  # record did not say -- where the library comes from, most of all, which is
  # what a consumer resolving its dependencies needs and what an installed
  # library has no reason to state about itself.
  file(GLOB ports "${where}/*/port.cmake")
  file(GLOB needed "${where}/*/needed-by-*.cmake")
  list(APPEND ports ${needed})
  foreach(port IN LISTS ports)
    get_filename_component(directory "${port}" DIRECTORY)
    set_property(GLOBAL PROPERTY CME_PORT_ORIGIN "${origin}")
    set_property(GLOBAL PROPERTY CME_PORT_DIRECTORY "${directory}")
    set_property(GLOBAL PROPERTY CME_PORT_FILE "${port}")
    include("${port}")
  endforeach()
  set_property(GLOBAL PROPERTY CME_PORT_ORIGIN "")
  set_property(GLOBAL PROPERTY CME_PORT_DIRECTORY "")
  set_property(GLOBAL PROPERTY CME_PORT_FILE "")
endfunction()

# Every prefix this configuration would look in, that has ports in it.
function(cme_system_port_directories out)
  set(prefixes "")
  foreach(list IN ITEMS CMAKE_PREFIX_PATH CMAKE_SYSTEM_PREFIX_PATH)
    list(APPEND prefixes ${${list}})
  endforeach()
  if(DEFINED ENV{CMAKE_PREFIX_PATH})
    file(TO_CMAKE_PATH "$ENV{CMAKE_PREFIX_PATH}" from_environment)
    list(APPEND prefixes ${from_environment})
  endif()
  list(APPEND prefixes "${CMAKE_STAGING_PREFIX}" "${CMAKE_INSTALL_PREFIX}")
  # By where they really are, not by how they were spelled. A system prefix
  # list holds both `/` and `/usr`, and on a machine where one is a link to
  # the other those are one directory under two names -- read twice, so every
  # port in it was declared twice and announced itself as merging with
  # itself.
  set(found "")
  foreach(prefix IN LISTS prefixes)
    if(NOT prefix)
      continue()
    endif()
    set(ports "${prefix}/${CME_EXPORT_DESTINATION}")
    if(NOT IS_DIRECTORY "${ports}")
      continue()
    endif()
    get_filename_component(ports "${ports}" REALPATH)
    list(APPEND found "${ports}")
  endforeach()
  if(found)
    list(REMOVE_DUPLICATES found)
  endif()
  set(${out} "${found}" PARENT_SCOPE)
endfunction()

# What was noticed about a port while it was declared, said now that
# something wants it.
function(cme_say_notes port)
  get_property(notes GLOBAL PROPERTY CME_PORT_${port}_NOTES)
  if(NOT notes)
    return()
  endif()
  foreach(one IN LISTS notes)
    message(STATUS "cmake-everywhere: ${one}")
  endforeach()
  set_property(GLOBAL PROPERTY CME_PORT_${port}_NOTES "")
endfunction()

# Every find_package this build answered, and the directory it was asked
# from. A library's dependencies are what it asked for while it was built,
# which is a truer list than one kept by hand in a port.
function(cme_note_ask port)
  if(NOT CME_EXPORT_PORTS)
    return()
  endif()
  set_property(GLOBAL APPEND PROPERTY CME_ASK_DIRS
               "${CMAKE_CURRENT_SOURCE_DIR}")
  set_property(GLOBAL APPEND PROPERTY CME_ASK_PORTS "${port}")
endfunction()

# Called at the end of the top-level directory, when everything that was
# going to ask has asked.
function(cme_finish_exports)
  get_property(names GLOBAL PROPERTY CME_EXPORTING)
  get_property(dirs GLOBAL PROPERTY CME_ASK_DIRS)
  get_property(asked GLOBAL PROPERTY CME_ASK_PORTS)
  foreach(name IN LISTS names)
    # What was needed here, which is only knowable for something this build
    # actually configured.
    if(name STREQUAL PROJECT_NAME)
      set(home "${CMAKE_SOURCE_DIR}")
    else()
      get_property(home GLOBAL PROPERTY CME_TREE_${name})
    endif()
    set(needs "")
    if(home)
      set(index 0)
      foreach(directory IN LISTS dirs)
        list(GET asked ${index} port)
        math(EXPR index "${index} + 1")
        cmake_path(IS_PREFIX home "${directory}" NORMALIZE inside)
        if(inside AND NOT port STREQUAL name AND NOT port IN_LIST needs)
          list(APPEND needs "${port}")
        endif()
      endforeach()
    endif()

    # The record of a copy is written only where a copy was installed.
    #
    # This build installs its own library and nothing else: a dependency is
    # added with EXCLUDE_FROM_ALL and its install rules never run. Saying
    # what such a library "was installed with" describes a copy that is not
    # in this prefix, and the next build takes that description for an
    # installed library and compiles against whatever else is there.
    get_property(record GLOBAL PROPERTY CME_EXPORT_IS_RECORD_${name})
    cme_enabled_features(${name} built_with)
    if(NOT record)
      get_property(exported GLOBAL PROPERTY CME_EXPORTED_${name})
      get_property(own GLOBAL PROPERTY CME_OWN_DECLARATION_${name})
      get_property(installed GLOBAL PROPERTY CME_PORT_${name}_VERSION_INSTALLED)
      if(own)
        # The library said what it is, in its own tree: that, and not what
        # this project pinned of it, goes beside the project -- but at the
        # revision this build had of it. A library names the branch it lives
        # on (main), and the next build that reads this fetches what it
        # names: whatever main had become by then, a library the copy beside
        # it was never built with. Where the revision built is known, that is
        # what is said.
        get_property(built_revision GLOBAL PROPERTY CME_BUILT_REVISION_${name})
        if(built_revision)
          cme_quote(value "${built_revision}")
          if(own MATCHES "\n  GIT_TAG \"[^\"]*\"\n")
            string(REGEX REPLACE "\n  GIT_TAG \"[^\"]*\"\n" "\n  GIT_TAG \"${value}\"\n" own "${own}")
          else()
            string(REGEX REPLACE "\\)\n$" "  GIT_TAG \"${value}\"\n)\n" own "${own}")
          endif()
        endif()
        file(WRITE "${exported}" "${own}")
        install(FILES "${exported}" DESTINATION "${CME_EXPORT_DESTINATION}/${name}")
        continue()
      endif()
      if(installed)
        # A prefix has the library's own port already: nothing said for it.
        continue()
      endif()
      install(FILES "${exported}" DESTINATION "${CME_EXPORT_DESTINATION}/${name}")
      # What this library needed here is still worth saying -- it is a fact
      # about the library, and the next project reading this would otherwise
      # have to find it out by building. What is not said is what a copy in
      # this prefix is, because there is no copy of it in this prefix.
      cme_export_line(${name}
        "# Declared by ${PROJECT_NAME}, which needs this library. What is")
      cme_export_line(${name}
        "# installed here, if anything is, says so in port.cmake beside this.")
      if(needs)
        set(said "cme_port_needs(${name}")
        foreach(item IN LISTS needs)
          cme_quote(value "${item}")
          string(APPEND said " \"${value}\"")
        endforeach()
        cme_export_line(${name} "${said})")
      endif()
      continue()
    endif()
    cme_port_field(built_version ${name} VERSION)
    set(copy "cme_installed_with(${name}")
    if(built_version)
      cme_quote(value "${built_version}")
      string(APPEND copy " VERSION \"${value}\"")
    endif()
    # Which revision this copy is, where that is knowable. A version says
    # which release a library is and says nothing about which build of a
    # branch: two copies of skiff at 0.1 can be a month apart. A project that
    # pins a commit is asking for one of them, and this is what lets the
    # answer be checked instead of assumed.
    get_property(built_revision GLOBAL PROPERTY CME_BUILT_REVISION_${name})
    # A library fetched by a build knows its revision because the build
    # fetched it. A library built from its own tree has to look: this is a
    # project installing itself, and the tree it is being built from is a
    # checkout of some commit. Without this an installed skiff said which
    # version it was and never which build of it, so a project pinning a
    # commit had nothing to compare against and took whatever was there.
    if(NOT built_revision AND IS_DIRECTORY "${CMAKE_SOURCE_DIR}/.git")
      if(NOT GIT_EXECUTABLE)
        find_package(Git QUIET)
      endif()
    endif()
    if(NOT built_revision AND GIT_EXECUTABLE AND
       IS_DIRECTORY "${CMAKE_SOURCE_DIR}/.git")
      execute_process(
        COMMAND "${GIT_EXECUTABLE}" -C "${CMAKE_SOURCE_DIR}" rev-parse HEAD
        OUTPUT_VARIABLE built_revision OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET RESULT_VARIABLE told)
      if(NOT told EQUAL 0)
        set(built_revision "")
      endif()
    endif()
    if(built_revision)
      cme_quote(value "${built_revision}")
      string(APPEND copy " REVISION \"${value}\"")
    endif()
    foreach(kind FEATURES NEEDED)
      if(kind STREQUAL "FEATURES")
        set(items "${built_with}")
      else()
        set(items "${needs}")
      endif()
      if(NOT items)
        continue()
      endif()
      string(APPEND copy " ${kind}")
      foreach(item IN LISTS items)
        cme_quote(value "${item}")
        string(APPEND copy " \"${value}\"")
      endforeach()
    endforeach()
    cme_export_line(${name} "${copy})")

    # And what the library needs, which is a different statement and a
    # narrower one. What it needed here is what it needed with these features
    # on; declaring that as what the library needs would make the next
    # project build a dependency it never asked for. So it is declared only
    # when nothing was on, and otherwise it stays where it belongs, in the
    # line above, as a fact about this copy.
    if(NOT needs)
      continue()
    endif()
    if(built_with)
      list(JOIN built_with ", " listed_on)
      message(STATUS
        "cmake-everywhere: ${name} was built with ${listed_on}, so what it "
        "needed is written as this copy's rather than as the library's")
      continue()
    endif()
    set(said "cme_port_needs(${name}")
    foreach(item IN LISTS needs)
      cme_quote(value "${item}")
      string(APPEND said " \"${value}\"")
    endforeach()
    cme_export_line(${name} "${said})")
    list(JOIN needs " " listed_needs)
    message(STATUS
      "cmake-everywhere: ${name} needs ${listed_needs}, and its exported port "
      "now says so")
  endforeach()
endfunction()

# Which port answers for a pkg-config module.
#
# The ports already say it, the other way round: SYSTEM_PKGCONFIG is how a
# port says which modules a machine may have it as. Read backwards it says
# which port a module is, and that is what a pkg_check_modules call needs.
#
# Those are two questions, and a port can answer one and not the other.
# "Which module names mean this library" is a fact about the library;
# "which of them may answer for it" is a judgement about copies of it this
# build did not make. Skia is where they came apart: what an installed Skia
# was compiled with cannot be read from a .pc file and its features are
# exactly that, so the port refuses to take a system copy -- and it is
# still the port that the module `skia` means. PKGCONFIG_NAMES says the
# first without the second.
function(cme_pkgconfig_port out module)
  set(${out} "" PARENT_SCOPE)
  # The ports have to be read before they can be asked, and nothing has
  # necessarily read them yet: they are loaded by the first find_package
  # that reaches the provider, and find_package(PkgConfig) is answered
  # before that -- it is the call that installs this. A project whose first
  # question is a pkg-config one therefore asked an empty registry, was told
  # no port answers for zlib, and went to pkg-config. It linked, because the
  # machine has zlib, which is why this stood.
  cme_load_registry()
  get_property(names GLOBAL PROPERTY CME_PORTS)
  foreach(port IN LISTS names)
    cme_port_field(named ${port} PKGCONFIG_NAMES)
    if(module IN_LIST named)
      set(${out} "${port}" PARENT_SCOPE)
      return()
    endif()
    cme_port_field(mapping ${port} SYSTEM_PKGCONFIG)
    foreach(pair IN LISTS mapping)
      if(pair MATCHES "^([^:]+):(.+)$")
        set(named "${CMAKE_MATCH_1}")
      else()
        set(named "${pair}")
      endif()
      # An entry can name several modules that are the same library, and
      # a call asking for any one of them is asking for this port.
      string(REPLACE "|" ";" alternatives "${named}")
      if(module IN_LIST alternatives)
        set(${out} "${port}" PARENT_SCOPE)
        return()
      endif()
    endforeach()
  endforeach()
endfunction()

# pkg_check_modules, answered the same way find_package is.
#
# A dependency provider is offered find_package and nothing else, so a
# project -- or a library this build added -- that asks pkg-config instead
# goes straight past all of this: it finds the system's copy or it finds
# nothing, and nothing here hears the question. That is a hole of the same
# shape as a system config file resolving its own components, which this
# already closes.
#
# CMake lets a command be redefined, and the one that was there stays
# reachable with an underscore, so the real pkg_check_modules is still what
# answers everything this cannot.
#
# Only a REQUIRED call is answered here. Without REQUIRED the question is
# "does this machine have it", and a build that answered that by building
# the library would be answering a different question: an optional
# dependency would become a compulsory download.
# A function rather than a macro, and that is not a style choice.
#
# A macro's body is re-scanned with the macro's own arguments substituted
# into it, and a macro defined inside a macro is defined out of that
# substituted text: the ${ARGN} of the inner one was replaced by the empty
# ARGN of the outer one before it ever existed. Every call then arrived with
# no arguments at all, and the real pkg_check_modules said so -- "invoked
# with incorrect arguments" -- from a line that plainly passes it several.
# A function's body is not substituted, so what is defined inside one is
# what was written.
# Installed again on every find_package(PkgConfig), and that is not
# belt-and-braces either.
#
# FindPkgConfig is a find module, and a find module is read again every time
# it is found: the second find_package(PkgConfig) in a build re-runs the
# file, which defines pkg_check_modules again -- over this one. skiff asks
# for PkgConfig itself, so from that point on every pkg-config question in
# the build went to pkg-config, and the client linked the Skia built here
# while skiff linked the machine's. Installing once was installing until
# somebody else asked the same question.
#
# Redefining it again is what undoes that, and it nests correctly: each
# definition leaves the one before it reachable with an underscore, so the
# real one is still what answers everything this cannot.
function(cme_install_pkgconfig_override)
  if(COMMAND pkg_check_modules)

    # A macro rather than a function, because everything a caller of
    # pkg_check_modules reads afterwards is a variable it expects in its own
    # scope, and a macro is already there. It costs the use of return(),
    # which in a macro would return from whoever called it.
    macro(pkg_check_modules cme_pkg_prefix)
      set(cme_pkg_wanted "")
      set(cme_pkg_rest "")
      set(cme_pkg_required FALSE)
      set(cme_pkg_imported FALSE)
      foreach(cme_pkg_argument IN ITEMS ${ARGN})
        if(cme_pkg_argument STREQUAL "REQUIRED")
          set(cme_pkg_required TRUE)
        elseif(cme_pkg_argument STREQUAL "IMPORTED_TARGET")
          set(cme_pkg_imported TRUE)
        elseif(NOT cme_pkg_argument MATCHES
               "^(QUIET|GLOBAL|NO_CMAKE_PATH|NO_CMAKE_ENVIRONMENT_PATH)$")
          list(APPEND cme_pkg_wanted "${cme_pkg_argument}")
        endif()
        list(APPEND cme_pkg_rest "${cme_pkg_argument}")
      endforeach()

      # Only a REQUIRED call. Without it the question is "does this machine
      # have it", and answering that by building the library answers a
      # different one: an optional dependency would become a compulsory
      # download.
      set(cme_pkg_ports "")
      set(cme_pkg_ours ${cme_pkg_required})
      foreach(cme_pkg_spec IN LISTS cme_pkg_wanted)
        # "zlib >= 1.2" and "zlib>=1.2" are both spellings pkg-config takes.
        string(REGEX REPLACE "[ ]*[<>=]+.*$" "" cme_pkg_module "${cme_pkg_spec}")
        cme_pkgconfig_port(cme_pkg_port "${cme_pkg_module}")
        if(cme_pkg_port)
          list(APPEND cme_pkg_ports "${cme_pkg_port}")
        else()
          set(cme_pkg_ours FALSE)
        endif()
      endforeach()

      if(NOT cme_pkg_ours)
        _pkg_check_modules(${cme_pkg_prefix} ${cme_pkg_rest})
      else()
        set(cme_pkg_targets "")
        set(cme_pkg_version "")
        foreach(cme_pkg_port IN LISTS cme_pkg_ports)
          cme_port_field(cme_pkg_names ${cme_pkg_port} PROVIDES)
          list(GET cme_pkg_names 0 cme_pkg_package)
          cme_find_package(${cme_pkg_package} REQUIRED QUIET)
          cme_port_targets(cme_pkg_theirs ${cme_pkg_port})
          foreach(cme_pkg_one IN LISTS cme_pkg_theirs)
            if(TARGET ${cme_pkg_one})
              list(APPEND cme_pkg_targets "${cme_pkg_one}")
            endif()
          endforeach()
          get_property(cme_pkg_at GLOBAL PROPERTY
                       CME_PROVIDED_VERSION_${cme_pkg_package})
          if(cme_pkg_at AND NOT cme_pkg_version)
            set(cme_pkg_version "${cme_pkg_at}")
          endif()
        endforeach()
        if(cme_pkg_targets)
          list(REMOVE_DUPLICATES cme_pkg_targets)
        endif()

        # What a caller reads afterwards. The include directories and the
        # link flags are on the targets, which is why these are empty rather
        # than missing: a caller that adds them adds nothing, and a caller
        # that checks them sees the shape it expects.
        set(${cme_pkg_prefix}_FOUND TRUE)
        set(${cme_pkg_prefix}_LIBRARIES ${cme_pkg_targets})
        set(${cme_pkg_prefix}_LINK_LIBRARIES ${cme_pkg_targets})
        set(${cme_pkg_prefix}_LDFLAGS ${cme_pkg_targets})
        set(${cme_pkg_prefix}_STATIC_LDFLAGS ${cme_pkg_targets})
        set(${cme_pkg_prefix}_STATIC_LIBRARIES ${cme_pkg_targets})
        set(${cme_pkg_prefix}_INCLUDE_DIRS "")
        set(${cme_pkg_prefix}_STATIC_INCLUDE_DIRS "")
        set(${cme_pkg_prefix}_LIBRARY_DIRS "")
        set(${cme_pkg_prefix}_CFLAGS_OTHER "")
        set(${cme_pkg_prefix}_STATIC_CFLAGS_OTHER "")
        set(${cme_pkg_prefix}_VERSION "${cme_pkg_version}")
        if(cme_pkg_imported AND NOT TARGET PkgConfig::${cme_pkg_prefix})
          add_library(PkgConfig::${cme_pkg_prefix} INTERFACE IMPORTED GLOBAL)
          if(cme_pkg_targets)
            set_property(TARGET PkgConfig::${cme_pkg_prefix} PROPERTY
                         INTERFACE_LINK_LIBRARIES ${cme_pkg_targets})
          endif()
        endif()
        list(JOIN cme_pkg_wanted ", " cme_pkg_listed)
        message(STATUS
          "cmake-everywhere: ${cme_pkg_listed} was asked for through "
          "pkg-config, and is answered the way find_package would be")
      endif()
    endmacro()
  endif()
endfunction()

function(cme_load_registry)
  get_property(loaded GLOBAL PROPERTY CME_REGISTRY_LOADED)
  if(loaded)
    return()
  endif()
  set_property(GLOBAL PROPERTY CME_REGISTRY_LOADED TRUE)
  foreach(spec IN LISTS CME_OVERLAYS)
    cme_overlay_directory(directory "${spec}")
    file(GLOB found "${directory}/*/port.cmake")
    if(NOT found)
      message(FATAL_ERROR
        "cmake-everywhere: the overlay ${spec} has no <name>/port.cmake "
        "under ${directory}. An overlay is laid out the way the registry "
        "is: one directory per port, with a port.cmake in it.")
    endif()
    cme_include_ports("${directory}" "the overlay ${spec}")
  endforeach()
  if(CME_SYSTEM_PORTS)
    cme_system_port_directories(prefixes)
    foreach(directory IN LISTS prefixes)
      cme_include_ports("${directory}" "the system, in ${directory}")
    endforeach()
  endif()
  cme_include_ports("${CME_REGISTRY}" "the registry")
  get_property(names GLOBAL PROPERTY CME_PORTS)
  list(LENGTH names count)
  message(STATUS "cmake-everywhere: ${count} ports")
endfunction()

# ---------------------------------------------------------------- resolving

function(cme_note_decision package how detail)
  set_property(GLOBAL APPEND PROPERTY CME_DECISIONS "${package} ${how} ${detail}")
  get_property(all GLOBAL PROPERTY CME_DECISIONS)
  list(JOIN all "\n" text)
  file(WRITE "${CME_LOCK_FILE}" "${text}\n")
endfunction()

function(cme_system_allowed out package)
  # A library nobody else has.
  #
  # A port may say SOURCE_ONLY, and what it means is that there is no
  # installed copy to find: the library is this project's own, or it is
  # published nowhere a machine would have it from. Looking for one wastes a
  # find_package, and -- worse -- CME_SYSTEM=ALWAYS would demand one and stop
  # a build over a library that no system was ever going to carry.
  #
  # The field was parsed and never read, so it said nothing until now.
  #
  # And a library that is built here for a different reason: a fork, or a
  # copy built with something switched on that no packaged one has. Whatever
  # a machine carries under that name is not it, and looking is not merely
  # wasted -- what answers is a Find module for the library this is not,
  # which finds something, and the build compiles against it. `SYSTEM NEVER`
  # is a port saying so, once, where the port is; the same thing said by a
  # build about one library is `CME_SYSTEM_<PACKAGE>=OFF`, and that is a
  # different statement by a different party.
  get_property(port GLOBAL PROPERTY CME_PROVIDER_${package})
  if(port)
    cme_port_field(only ${port} SOURCE_ONLY)
    cme_port_field(rule ${port} SYSTEM)
    if(only OR rule STREQUAL "NEVER")
      set(${out} OFF PARENT_SCOPE)
      return()
    endif()
  endif()
  string(TOUPPER "${package}" upper)
  if(DEFINED CME_SYSTEM_${upper})
    set(${out} "${CME_SYSTEM_${upper}}" PARENT_SCOPE)
    return()
  endif()

  # A pinned revision is not a version, and only one copy is it.
  #
  # A project that names a commit has said which build of the library it
  # means, and two copies of the same version can be a month apart -- which
  # is exactly how a library of one's own is developed. So where the project
  # pins a commit and a copy installed here says it is a different one, the
  # machine is not asked at all.
  #
  # Asked and refused later would be too late: looking for an installed copy
  # means reading its CMake configuration, and that defines the targets it
  # exports, in this build, for good. The port then builds beside them and
  # cannot take the names, so the consumer compiles against the copy that was
  # rejected. Deciding here is what keeps a rejected copy out of the build.
  #
  # A copy that says nothing about its revision is left alone: it was
  # installed by something that does not record one, and refusing every such
  # copy would refuse every distribution's package.
  if(port)
    cme_port_field(pinned ${port} GIT_TAG)
    get_property(installed_revision GLOBAL PROPERTY
                 CME_INSTALLED_REVISION_${port})
    get_property(installed_said GLOBAL PROPERTY CME_INSTALLED_SAID_${port})
    string(LENGTH "${pinned}" pinned_length)
    if(pinned_length EQUAL 40 AND pinned MATCHES "^[0-9a-f]+$" AND
       installed_said AND NOT installed_revision STREQUAL pinned)
      string(SUBSTRING "${pinned}" 0 8 pinned_short)
      if(installed_revision)
        string(SUBSTRING "${installed_revision}" 0 8 installed_short)
      else()
        # A copy installed by this, that does not say which revision it is.
        #
        # Left alone, it is a copy taken for every pin: the check above has
        # nothing to compare and lets it through, and a project pinning a
        # commit is compiled against a library that may be months from it.
        # A copy that was installed by anything else says nothing here at
        # all -- that is the distribution's package, and it is not refused.
        set(installed_short "of no stated revision")
      endif()
      message(STATUS
        "cmake-everywhere: the ${package} installed here is ${installed_short} "
        "and this build pins ${pinned_short}, so it is built here instead")
      set(${out} OFF PARENT_SCOPE)
      return()
    endif()
  endif()

  if(CME_SYSTEM STREQUAL "NEVER")
    set(${out} OFF PARENT_SCOPE)
  else()
    set(${out} ON PARENT_SCOPE)
  endif()
endfunction()

# A dependency may carry a floor: "ogg>=1.3" means this port does not work
# with anything older. Constraints are data in the registry, so the whole
# graph can be read before a single add_subdirectory has run.
# "ogg", "ogg>=1.3", "skia[vulkan]", "skia[vulkan,pdf]>=2" -- a dependency
# says which version it needs and which features it needs it to have.
function(cme_split_requirement spec out_name out_version out_features)
  set(rest "${spec}")
  set(features "")
  if(rest MATCHES "^([^[]+)\\[([^]]*)\\](.*)$")
    set(rest "${CMAKE_MATCH_1}${CMAKE_MATCH_3}")
    string(REPLACE "," ";" features "${CMAKE_MATCH_2}")
  endif()
  if(rest MATCHES "^([^><=]+)>=(.+)$")
    set(${out_name} "${CMAKE_MATCH_1}" PARENT_SCOPE)
    set(${out_version} "${CMAKE_MATCH_2}" PARENT_SCOPE)
  else()
    set(${out_name} "${rest}" PARENT_SCOPE)
    set(${out_version} "" PARENT_SCOPE)
  endif()
  set(${out_features} "${features}" PARENT_SCOPE)
endfunction()

# Walks the graph raising the floor on every port in it. This is the whole
# point of the constraints being data: a version asked for by something deep
# in the graph is known before the shallow end is built, so nothing has to be
# built twice and nothing ends up older than something else needed.
# Who asked for what. A conflict between two features is only useful to read
# if it says which two things wanted them, and by the time it is found the
# call that started it is several levels up.
function(cme_remember_why port feature reason)
  get_property(known GLOBAL PROPERTY CME_WHY_${port}_${feature})
  if(NOT known)
    set_property(GLOBAL PROPERTY CME_WHY_${port}_${feature} "${reason}")
  endif()
endfunction()

function(cme_why out port feature)
  get_property(reason GLOBAL PROPERTY CME_WHY_${port}_${feature})
  if(NOT reason)
    set(reason "something in the build")
  endif()
  set(${out} "${reason}" PARENT_SCOPE)
endfunction()

# A feature that turns on others: egl is gl reached differently, and
# fontconfig is not fontconfig without freetype under it. Applied
# transitively, because an implication can imply.
function(cme_expand_implications port features out)
  set(result "${features}")
  set(pending "${features}")
  while(pending)
    list(POP_FRONT pending feature)
    cme_feature_field(implied ${port} ${feature} IMPLIES)
    foreach(other IN LISTS implied)
      if(NOT other IN_LIST result)
        list(APPEND result "${other}")
        list(APPEND pending "${other}")
        cme_why(reason ${port} ${feature})
        cme_remember_why(${port} ${other} "${port}[${feature}], from ${reason}")
      endif()
    endforeach()
  endwhile()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Two features of one library that cannot both be on. Checked as they are
# gathered rather than at the end, so the error can name the two things that
# asked rather than the state they left behind.
function(cme_check_feature_conflicts port)
  cme_enabled_features(${port} enabled)
  foreach(feature IN LISTS enabled)
    cme_feature_field(against ${port} ${feature} CONFLICTS)
    foreach(other IN LISTS against)
      if(other IN_LIST enabled)
        cme_why(first ${port} ${feature})
        cme_why(second ${port} ${other})
        message(FATAL_ERROR
          "cmake-everywhere: ${port} cannot have both ${feature} and "
          "${other}.\n"
          "  ${feature} was asked for by ${first}\n"
          "  ${other} was asked for by ${second}")
      endif()
    endforeach()
  endforeach()
endfunction()

# A library, or a feature of one, that must not be in the build at all when
# this one is. Registered when it is learned and checked from both ends,
# because the two sides can arrive in either order.
function(cme_register_exclusions port features)
  cme_port_field(excluded ${port} EXCLUDES)
  set(reasons "${port}")
  foreach(feature IN LISTS features)
    cme_feature_field(extra ${port} ${feature} EXCLUDES)
    foreach(spec IN LISTS extra)
      list(APPEND excluded "${spec}")
      set(reasons "${reasons};${port}[${feature}]")
    endforeach()
  endforeach()
  set(index 0)
  foreach(spec IN LISTS excluded)
    list(LENGTH reasons count)
    if(index LESS count)
      list(GET reasons ${index} by)
    else()
      set(by "${port}")
    endif()
    math(EXPR index "${index} + 1")
    set_property(GLOBAL APPEND PROPERTY CME_EXCLUSIONS "${by}|${spec}")
  endforeach()
  cme_check_exclusions()
endfunction()

function(cme_check_exclusions)
  get_property(exclusions GLOBAL PROPERTY CME_EXCLUSIONS)
  foreach(entry IN LISTS exclusions)
    if(NOT entry MATCHES "^([^|]+)\\|(.+)$")
      continue()
    endif()
    set(by "${CMAKE_MATCH_1}")
    cme_split_requirement("${CMAKE_MATCH_2}" name unused wanted_features)
    get_property(required GLOBAL PROPERTY CME_REQUIREMENTS_VISITED_${name})
    if(NOT required)
      continue()
    endif()
    if(wanted_features)
      cme_enabled_features(${name} enabled)
      set(hit FALSE)
      foreach(feature IN LISTS wanted_features)
        if(feature IN_LIST enabled)
          set(hit TRUE)
          set(named "${name}[${feature}]")
        endif()
      endforeach()
      if(NOT hit)
        continue()
      endif()
    else()
      set(named "${name}")
    endif()
    cme_why(reason ${name} "")
    message(FATAL_ERROR
      "cmake-everywhere: ${by} cannot be in a build with ${named}, and both "
      "are.\n"
      "  ${named} was asked for by ${reason}")
  endforeach()
endfunction()

# The rules that can only be broken by turning something on. Checked while
# the graph is being walked, so the error names what asked.
function(cme_check_open_rules port)
  cme_enabled_features(${port} enabled)
  get_property(kinds GLOBAL PROPERTY CME_RULES_${port})
  set(index 0)
  foreach(kind IN LISTS kinds)
    get_property(members GLOBAL PROPERTY CME_RULE_${port}_${index})
    math(EXPR index "${index} + 1")
    if(NOT kind STREQUAL "AT_MOST_ONE_OF" AND NOT kind STREQUAL "EXACTLY_ONE_OF")
      continue()
    endif()
    set(on "")
    foreach(feature IN LISTS members)
      if(feature IN_LIST enabled)
        list(APPEND on "${feature}")
      endif()
    endforeach()
    list(LENGTH on count)
    if(count GREATER 1)
      set(lines "")
      foreach(feature IN LISTS on)
        cme_why(reason ${port} ${feature})
        string(APPEND lines "\n  ${feature} was asked for by ${reason}")
      endforeach()
      list(JOIN members ", " listed)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} can have at most one of ${listed}, and it "
        "has ${count}.${lines}")
    endif()
  endforeach()
endfunction()

# The rules that can only be broken by leaving something out, which is not
# known until nothing more can ask.
function(cme_check_closed_rules port)
  cme_enabled_features(${port} enabled)
  get_property(kinds GLOBAL PROPERTY CME_RULES_${port})
  set(index 0)
  foreach(kind IN LISTS kinds)
    get_property(members GLOBAL PROPERTY CME_RULE_${port}_${index})
    math(EXPR index "${index} + 1")
    # A feature that needs one of several others, and only when it is on
    # itself. Skia's GL backend is the case: it has to be told how to reach
    # GL -- EGL or GLX -- and with neither, Skia's own build quietly ends
    # the chain at GrGLMakeNativeInterface_none.cpp, which returns nothing.
    if(kind STREQUAL "WITH")
      set(rest "${members}")
      list(POP_FRONT rest trigger word)
      if(NOT trigger IN_LIST enabled OR NOT word STREQUAL "AT_LEAST_ONE_OF")
        continue()
      endif()
      set(on "")
      foreach(feature IN LISTS rest)
        if(feature IN_LIST enabled)
          list(APPEND on "${feature}")
        endif()
      endforeach()
      if(NOT on)
        list(JOIN rest ", " listed)
        message(FATAL_ERROR
          "cmake-everywhere: ${port}'s ${trigger} needs one of ${listed}, "
          "and this build asked for none of them. Ask for one with "
          "find_package COMPONENTS, or cme_features.")
      endif()
      continue()
    endif()
    if(NOT kind STREQUAL "AT_LEAST_ONE_OF" AND NOT kind STREQUAL "EXACTLY_ONE_OF")
      continue()
    endif()
    set(on "")
    foreach(feature IN LISTS members)
      if(feature IN_LIST enabled)
        list(APPEND on "${feature}")
      endif()
    endforeach()
    if(NOT on)
      list(JOIN members ", " listed)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} needs one of ${listed} and has none of "
        "them. Ask for one with find_package COMPONENTS, or cme_features.")
    endif()
  endforeach()
endfunction()

# A dependency that exists because a feature is off rather than on.
function(cme_absent_dependencies port out)
  cme_enabled_features(${port} enabled)
  get_property(kinds GLOBAL PROPERTY CME_RULES_${port})
  set(index 0)
  set(result "")
  foreach(kind IN LISTS kinds)
    get_property(members GLOBAL PROPERTY CME_RULE_${port}_${index})
    math(EXPR index "${index} + 1")
    if(NOT kind STREQUAL "WITHOUT")
      continue()
    endif()
    # WITHOUT <feature> DEPENDS <spec>...
    list(GET members 0 feature)
    if(feature IN_LIST enabled)
      continue()
    endif()
    list(FIND members "DEPENDS" at)
    if(at LESS 0)
      continue()
    endif()
    math(EXPR at "${at} + 1")
    list(LENGTH members count)
    while(at LESS count)
      list(GET members ${at} spec)
      list(APPEND result "${spec}")
      math(EXPR at "${at} + 1")
    endwhile()
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# What a library is under, and whether this build will have it.
function(cme_check_licence port reason)
  if(NOT CME_ACCEPT_LICENSES)
    return()
  endif()
  cme_port_field(licence ${port} LICENSE)
  if(NOT licence)
    message(FATAL_ERROR
      "cmake-everywhere: this build only accepts ${CME_ACCEPT_LICENSES}, and "
      "the ${port} port does not say what it is under. Add LICENSE to it.")
  endif()
  foreach(one IN LISTS licence)
    if(NOT one IN_LIST CME_ACCEPT_LICENSES)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} is ${one} and this build accepts only "
        "${CME_ACCEPT_LICENSES}. It was asked for by ${reason}.")
    endif()
  endforeach()
endfunction()

function(cme_require port version features reason)
  cme_port_field(exists ${port} PROVIDES)
  if(NOT exists)
    message(FATAL_ERROR
      "cmake-everywhere: ${reason} needs ${port}, and there is no port called "
      "that in ${CME_REGISTRY}.")
  endif()
  get_property(have GLOBAL PROPERTY CME_REQUIRED_VERSION_${port})
  get_property(visited GLOBAL PROPERTY CME_REQUIREMENTS_VISITED_${port})
  cme_remember_why(${port} "" "${reason}")
  set_property(GLOBAL APPEND PROPERTY CME_TOUCHED "${port}")
  # And now that something has asked for it, what its port file says is a fact
  # about this build rather than about the registry.
  cme_lock_port_file("${port}")
  cme_schedule_finish()
  if(version AND (NOT have OR have VERSION_LESS version))
    set_property(GLOBAL PROPERTY CME_REQUIRED_VERSION_${port} "${version}")
    # A raised floor has to be pushed down again: what this port needs may
    # need more of something else at the new version.
    set(visited FALSE)
  endif()
  # The same for features, and for the same reason: a feature can bring
  # dependencies of its own, and those have to be walked too.
  cme_port_field(declared ${port} FEATURES)
  # Whether there is anything to check a name against. A port with a file of
  # its own declares what it has before anyone can ask for it; one without a
  # file is a name and where the source comes from, and its features are the
  # library's own, declared in the library's CMakeLists -- which this call is
  # deciding whether to read.
  get_property(cme_port_dirs GLOBAL PROPERTY CME_PORT_${port}_DESCRIBED)
  # cme_features() is called before the registry is loaded, so its names can
  # only be checked here.
  foreach(feature IN LISTS CME_FEATURES_${port} CME_FEATURES_OFF_${port})
    cme_platform_feature(platform "${feature}")
    if(platform)
      message(FATAL_ERROR
        "cmake-everywhere: this build names ${feature} as a feature of "
        "${port}. ${feature} is a platform: it is on when the build is for "
        "that platform and off when it is not, and neither asking for it nor "
        "refusing it changes what this build is for.")
    endif()
    # Checked where there is something to check against: refusing a name a
    # partial port has not declared yet would refuse the only way a project
    # has of asking a library it took that way for anything at all.
    if(NOT feature IN_LIST declared AND cme_port_dirs)
      message(FATAL_ERROR
        "cmake-everywhere: this build names a feature ${feature} for ${port}, "
        "and the port has none by that name. It has: ${declared}")
    endif()
  endforeach()
  get_property(known GLOBAL PROPERTY CME_REQUIRED_FEATURES_${port})
  foreach(feature IN LISTS features)
    cme_platform_feature(platform "${feature}")
    if(platform)
      message(FATAL_ERROR
        "cmake-everywhere: ${reason} asks ${port} for ${feature}, which is a "
        "platform rather than a feature to ask for: it is on for every port "
        "when the build is for that platform. A dependency that only exists "
        "there belongs in cme_port_feature(${port} ${feature} DEPENDS ...).")
    endif()
    # And the same where a requirement names it: a port with no file of its
    # own has not declared anything yet, and what it will declare is read
    # after this.
    if(NOT feature IN_LIST declared AND cme_port_dirs)
      message(FATAL_ERROR
        "cmake-everywhere: ${reason} asks ${port} for a feature called "
        "${feature}, and the port has none by that name. It has: ${declared}")
    endif()
    cme_feature_refused(refused ${port} ${feature})
    if(refused)
      message(FATAL_ERROR
        "cmake-everywhere: ${reason} needs ${port} with ${feature}, and this "
        "build refuses ${feature}. One of the two has to give: ask for it, or "
        "stop needing it.")
    endif()
    cme_remember_why(${port} ${feature} "${reason}")
  endforeach()
  # What is going to be on, which is what was asked for here, what the
  # project asked for by variable, and everything those imply, as far as the
  # chain goes. Checked against the refusals here rather than before the
  # expanding: a feature reached through two links is as much a feature this
  # build will have as one that was named, and refusing it while asking for
  # something that needs it is the same contradiction either way.
  list(APPEND features ${CME_FEATURES_${port}})
  cme_expand_implications(${port} "${features}" features)
  foreach(feature IN LISTS features)
    cme_feature_refused(refused ${port} ${feature})
    if(refused)
      cme_why(chain ${port} ${feature})
      message(FATAL_ERROR
        "cmake-everywhere: ${port} is asked for with ${feature} -- by "
        "${chain} -- and this build refuses ${feature}. One of the two has "
        "to give: ask for it, or stop needing it.")
    endif()
  endforeach()
  foreach(feature IN LISTS features)
    if(NOT feature IN_LIST known)
      list(APPEND known "${feature}")
      set(visited FALSE)
    endif()
  endforeach()
  set_property(GLOBAL PROPERTY CME_REQUIRED_FEATURES_${port} "${known}")
  if(visited)
    return()
  endif()
  set_property(GLOBAL PROPERTY CME_REQUIREMENTS_VISITED_${port} TRUE)

  cme_port_for_here(here ${port})
  if(NOT here)
    cme_port_field(systems ${port} SYSTEMS)
    cme_platform_features(platforms)
    message(FATAL_ERROR
      "cmake-everywhere: ${reason} needs ${port}, and ${port} is only for "
      "${systems}. This build is for ${platforms}.")
  endif()
  cme_check_licence(${port} "${reason}")
  cme_enabled_features(${port} enabled)
  cme_check_feature_conflicts(${port})
  cme_check_open_rules(${port})
  cme_register_exclusions(${port} "${enabled}")

  cme_port_depends(depends ${port})
  cme_absent_dependencies(${port} absent)
  list(APPEND depends ${absent})
  set(reasons "")
  foreach(spec IN LISTS depends)
    list(APPEND reasons "${port}")
  endforeach()
  foreach(feature IN LISTS enabled)
    cme_feature_field(extra ${port} ${feature} DEPENDS)
    foreach(spec IN LISTS extra)
      list(APPEND depends "${spec}")
      list(APPEND reasons "${port}[${feature}]")
    endforeach()
  endforeach()
  # A virtual port builds nothing, so a feature of its own that says how
  # things are built -- one that sets options rather than bringing a part in
  # -- has nowhere to take effect but in its parts. It means the same there:
  # Boost asked for with modules is each of its pieces built as a module. So
  # it is asked of every part that declares a feature by the same name, and
  # left alone where a part has none. Without this,
  #
  #   cme_find_package(Boost COMPONENTS pfr[modules])
  #
  # turned modules on for the name Boost, which set BOOST_USE_MODULES where
  # nothing is built, and built Boost.PFR as headers.
  set(handed_down "")
  cme_port_field(virtual ${port} VIRTUAL)
  if(virtual)
    foreach(feature IN LISTS enabled)
      cme_feature_field(options ${port} ${feature} OPTIONS)
      if(options)
        list(APPEND handed_down "${feature}")
      endif()
    endforeach()
  endif()
  set(index 0)
  foreach(spec IN LISTS depends)
    list(GET reasons ${index} by)
    math(EXPR index "${index} + 1")
    cme_split_requirement("${spec}" name wanted wanted_features)
    if(handed_down)
      cme_port_field(part_declared ${name} FEATURES)
      foreach(feature IN LISTS handed_down)
        if(feature IN_LIST part_declared AND NOT feature IN_LIST wanted_features)
          list(APPEND wanted_features "${feature}")
        endif()
      endforeach()
    endif()
    cme_require("${name}" "${wanted}" "${wanted_features}" "${by}")
  endforeach()
endfunction()

# Everything asked of this port by anything, plus whatever the project asked
# for directly.
function(cme_enabled_features port out)
  get_property(enabled GLOBAL PROPERTY CME_REQUIRED_FEATURES_${port})
  # What a find_package listed under OPTIONAL_COMPONENTS: build it with
  # these, but do not refuse an installed copy for want of them.
  get_property(wanted GLOBAL PROPERTY CME_WANTED_FEATURES_${port})
  list(APPEND enabled ${wanted})
  list(APPEND enabled ${CME_FEATURES_${port}})
  # And what a find_package asked of a port that has no file of its own: a
  # project declared it with a name and where the source comes from, which is
  # all it takes to use a library the registry does not know. The features of
  # such a port belong to the library and are declared where the library is
  # read, which is after the asking. So a name nothing has explained yet is a
  # feature here -- and is what the library reads, before it declares
  # anything, to be built the way it was asked for.
  #
  # Only for a port like that. A port with a file of its own declares what it
  # has, and a name it does not declare is somebody's own component:
  # libsndfile asks Vorbis for Enc and File, and Vorbis is not a different
  # library for having been asked.
  get_property(described GLOBAL PROPERTY CME_PORT_${port}_DESCRIBED)
  if(NOT described)
    get_property(components GLOBAL PROPERTY CME_ASKED_COMPONENTS_${port})
    list(APPEND enabled ${components})
    get_property(components GLOBAL PROPERTY CME_WANTED_COMPONENTS_${port})
    list(APPEND enabled ${components})
  endif()
  # A feature the library says is on unless somebody says otherwise, and one
  # a project wants wherever it exists.
  cme_port_field(declared ${port} FEATURES)
  cme_machine_capabilities()
  foreach(feature IN LISTS declared)
    # What the machine can do is not something to ask for. A feature whose
    # name begins with _machine_ is on where the machine can do what the
    # rest of the name says and off where it cannot, whoever asked for
    # what: a wasm build compiled without -pthread has no threads, and a
    # library told to use them there compiles code that will not link.
    if(feature MATCHES "^_machine_(.+)$")
      set(cme_capability "${CMAKE_MATCH_1}")
      string(TOUPPER "${cme_capability}" cme_capability)
      if(CME_MACHINE_${cme_capability})
        list(APPEND enabled "${feature}")
      else()
        list(REMOVE_ITEM enabled "${feature}")
      endif()
      continue()
    endif()
    cme_feature_field(default ${port} ${feature} DEFAULT)
    if(default OR feature IN_LIST CME_DEFAULT_FEATURES)
      list(APPEND enabled "${feature}")
    endif()
  endforeach()
  # What those imply, which until now was expanded only for the features a
  # find_package call named. A feature asked for by cme_features(), by
  # -DCME_FEATURES_<port>=, or one the port has on by default, implies
  # exactly the same things -- and did not bring them, so a library was on
  # without what it is built on being on, and a rule about the two of them
  # was checked against a set that was never assembled.
  # A rule that states a minimum does not say which to take, so the first
  # named is taken -- and said, because a choice nobody made is still a
  # choice somebody has to know about.
  get_property(asked GLOBAL PROPERTY CME_ASKED_RULES_${port})
  foreach(rule IN LISTS asked)
    string(REPLACE "|" ";" parts "${rule}")
    list(POP_FRONT parts kind)
    if(NOT kind STREQUAL "AT_LEAST_ONE_OF" AND NOT kind STREQUAL "EXACTLY_ONE_OF")
      continue()
    endif()
    set(count 0)
    foreach(item IN LISTS parts)
      if(item IN_LIST enabled)
        math(EXPR count "${count} + 1")
      endif()
    endforeach()
    if(count EQUAL 0)
      list(GET parts 0 first)
      list(JOIN parts ", " listed)
      get_property(said GLOBAL PROPERTY CME_SAID_RULE_${port}_${first})
      if(NOT said)
        message(STATUS
          "cmake-everywhere: ${port} is built with ${first}, because this "
          "build asked for one of ${listed} and named none")
        set_property(GLOBAL PROPERTY CME_SAID_RULE_${port}_${first} TRUE)
      endif()
      list(APPEND enabled "${first}")
    endif()
  endforeach()
  # The platform. Added before the implications are walked, because a
  # platform feature brings dependencies the same way any other feature
  # does, and after everything else, because nothing here can turn it on or
  # off: what this build is for was settled by the toolchain.
  cme_port_platform_features(${port} platforms)
  foreach(feature IN LISTS platforms)
    cme_remember_why(${port} ${feature} "the platform this build is for")
  endforeach()
  list(APPEND enabled ${platforms})
  cme_expand_implications(${port} "${enabled}" enabled)
  set(result "")
  foreach(feature IN LISTS enabled)
    # An empty item is not a feature. A list of two of them is still a list,
    # and if(list) is true for it -- which is how "built with , so what it
    # needed is not written down" came to be printed about a library with no
    # features at all.
    if(NOT feature)
      continue()
    endif()
    cme_feature_refused(refused ${port} ${feature})
    if(NOT refused)
      list(APPEND result "${feature}")
    endif()
  endforeach()
  if(result)
    list(REMOVE_DUPLICATES result)
    list(SORT result)
  endif()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# The features somebody asked for, as opposed to the ones the port has on
# unless told otherwise.
#
# The difference matters for a copy of a library that is already on the
# machine. A feature that was asked for is a requirement: a copy without it
# is the wrong copy. A feature that is merely on by default says what to
# build when there is nothing to take -- glfw builds both backends because
# both are useful, not because a program needs both -- and judging an
# installed copy by it rejects every copy a distribution ships.
function(cme_requested_features port out)
  get_property(enabled GLOBAL PROPERTY CME_REQUIRED_FEATURES_${port})
  list(APPEND enabled ${CME_FEATURES_${port}})
  cme_port_field(declared ${port} FEATURES)
  foreach(feature IN LISTS declared)
    if(feature IN_LIST CME_DEFAULT_FEATURES)
      list(APPEND enabled "${feature}")
    endif()
  endforeach()
  # A platform is asked for rather than merely defaulted: an installed copy
  # built without what the port says this platform needs is the wrong copy,
  # the same as one built without a feature somebody named.
  cme_port_platform_features(${port} platforms)
  list(APPEND enabled ${platforms})
  cme_expand_implications(${port} "${enabled}" enabled)
  set(result "")
  foreach(feature IN LISTS enabled)
    if(NOT feature)
      continue()
    endif()
    cme_feature_refused(refused ${port} ${feature})
    if(NOT refused)
      list(APPEND result "${feature}")
    endif()
  endforeach()
  if(result)
    list(REMOVE_DUPLICATES result)
    list(SORT result)
  endif()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Whether a set of features satisfies what the port says a build of it must
# have. Only the rules that state a minimum: a copy with too few backends is
# not a copy this build can use, and a copy with more of something than a
# rule allows is somebody else's build being generous.
# A rule a consumer stated in its find_package call, in the same shape as one
# the port states about itself: "KIND|a|b|c".
function(cme_asked_rules_allow ok why port present)
  set(${ok} TRUE PARENT_SCOPE)
  set(${why} "" PARENT_SCOPE)
  get_property(rules GLOBAL PROPERTY CME_ASKED_RULES_${port})
  foreach(rule IN LISTS rules)
    string(REPLACE "|" ";" parts "${rule}")
    list(POP_FRONT parts kind)
    set(count 0)
    foreach(item IN LISTS parts)
      if(item IN_LIST present)
        math(EXPR count "${count} + 1")
      endif()
    endforeach()
    list(JOIN parts ", " listed)
    if(kind STREQUAL "AT_LEAST_ONE_OF" AND count EQUAL 0)
      set(${ok} FALSE PARENT_SCOPE)
      set(${why} "this build asked for one of ${listed} and it has none"
          PARENT_SCOPE)
      return()
    elseif(kind STREQUAL "EXACTLY_ONE_OF" AND NOT count EQUAL 1)
      set(${ok} FALSE PARENT_SCOPE)
      set(${why} "this build asked for exactly one of ${listed} and it has "
                 "${count}" PARENT_SCOPE)
      return()
    elseif(kind STREQUAL "AT_MOST_ONE_OF" AND count GREATER 1)
      set(${ok} FALSE PARENT_SCOPE)
      set(${why} "this build asked for at most one of ${listed} and it has "
                 "${count}" PARENT_SCOPE)
      return()
    endif()
  endforeach()
endfunction()

function(cme_rules_allow ok why port present)
  set(${ok} TRUE PARENT_SCOPE)
  set(${why} "" PARENT_SCOPE)
  cme_asked_rules_allow(asked reason ${port} "${present}")
  if(NOT asked)
    set(${ok} FALSE PARENT_SCOPE)
    set(${why} "${reason}" PARENT_SCOPE)
    return()
  endif()
  get_property(rules GLOBAL PROPERTY CME_RULES_${port})
  set(index 0)
  foreach(kind IN LISTS rules)
    get_property(items GLOBAL PROPERTY CME_RULE_${port}_${index})
    math(EXPR index "${index} + 1")
    if(kind STREQUAL "WITH")
      # WITH <feature> AT_LEAST_ONE_OF <a> <b>: a requirement that only
      # applies when that feature is there.
      list(GET items 0 with)
      list(LENGTH items length)
      if(length LESS 3)
        continue()
      endif()
      list(GET items 1 inner)
      if(NOT inner STREQUAL "AT_LEAST_ONE_OF" OR NOT with IN_LIST present)
        continue()
      endif()
      list(SUBLIST items 2 -1 items)
    elseif(NOT kind STREQUAL "AT_LEAST_ONE_OF"
           AND NOT kind STREQUAL "EXACTLY_ONE_OF")
      continue()
    endif()
    set(count 0)
    foreach(item IN LISTS items)
      if(item IN_LIST present)
        math(EXPR count "${count} + 1")
      endif()
    endforeach()
    if(count EQUAL 0)
      list(JOIN items ", " listed)
      set(${ok} FALSE PARENT_SCOPE)
      set(${why} "it has none of ${listed}" PARENT_SCOPE)
      return()
    endif()
  endforeach()
endfunction()

# The version this port is going to be built at: what it pins, unless
# something needs more, unless the project said otherwise.
function(cme_effective_version port out)
  cme_port_field(result ${port} VERSION)
  if(CME_VERSION_${port})
    set(result "${CME_VERSION_${port}}")
  else()
    get_property(required GLOBAL PROPERTY CME_REQUIRED_VERSION_${port})
    if(required AND result VERSION_LESS required)
      set(result "${required}")
    endif()
  endif()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# A system copy is a copy somebody else built, and what they built it with is
# not written anywhere a build system can read. What can be read is whether
# the result has the thing in it: a header that only exists when a feature was
# on, a symbol that is only compiled when it was. A feature says what to look
# for, and a system copy that does not have it is not rejected loudly -- it
# simply is not the copy this build can use, and the port is built instead.
# What to do about the features a system copy turned out not to have, when
# nobody asked for them. The port's rules are what a build of this library
# must satisfy, so they are what an installed one is judged by.
function(cme_system_rules_or_build out package port present absent)
  cme_rules_allow(ok why ${port} "${present}")
  if(NOT ok)
    list(JOIN absent ", " listed)
    message(STATUS
      "cmake-everywhere: the ${package} installed here is missing ${listed} "
      "and ${why}, so it is built here instead")
    set(${out} FALSE PARENT_SCOPE)
    return()
  endif()
  if(absent)
    list(JOIN absent ", " listed)
    list(JOIN present ", " kept)
    if(NOT kept)
      set(kept "nothing")
    endif()
    message(STATUS
      "cmake-everywhere: the ${package} installed here has no ${listed}, "
      "which nothing asked for; it is used with ${kept}")
  endif()
  set(${out} TRUE PARENT_SCOPE)
endfunction()

# What a probe is compiled with besides the build's own flags: no
# optimisation.
#
# A probe asks whether a copy has an entry point by taking its address --
# "return fn == nullptr;" -- and linking. An optimiser knows a function's
# address is never null, folds the comparison to false and drops the
# reference, and the program links whether or not the copy has the symbol:
# at -O2 every such probe said yes. A Skia with no GIF decoder was taken as
# having one, SK_CODEC_DECODES_GIF was defined, and the consumer's own link
# failed on SkGifDecoder. Last on the line, so it wins over the build's -O.
function(cme_probe_flags out)
  if(MSVC OR CMAKE_CXX_COMPILER_FRONTEND_VARIANT STREQUAL "MSVC")
    set(${out} "/Od" PARENT_SCOPE)
  else()
    set(${out} "-O0" PARENT_SCOPE)
  endif()
endfunction()

function(cme_system_has_features out package port features)
  set(${out} TRUE PARENT_SCOPE)
  # If the copy says what it was built with, that is the answer. Looking for
  # a symbol is what you do when nobody will tell you: it can only find what
  # a feature happens to add to the interface, and a feature that changes
  # behaviour without adding a symbol is invisible to it.
  cme_requested_features(${port} asked)

  # A feature no installed copy is taken for: Boost built as modules is a
  # build of this project's own, with its compiler and its flags, and a
  # distribution's Boost -- headers in /usr/include, no module -- has nothing
  # a check could find missing, so without this it is taken at its word and
  # the module is never built.
  #
  foreach(feature IN LISTS features)
    cme_feature_field(built_here ${port} ${feature} BUILT_HERE)
    if(built_here)
      message(STATUS
        "cmake-everywhere: ${port}[${feature}] was asked for, and no "
        "installed ${package} is taken for it, so it is built here")
      set(${out} FALSE PARENT_SCOPE)
      return()
    endif()
  endforeach()

  cme_port_field(cme_family ${port} FAMILY)
  if(cme_family)
    get_property(cme_family_answer GLOBAL PROPERTY CME_FAMILY_${cme_family}_ANSWER)
    if(NOT cme_family_answer)
      get_property(cme_all_ports GLOBAL PROPERTY CME_PORTS)
      foreach(cme_other IN LISTS cme_all_ports)
        cme_port_field(cme_other_family ${cme_other} FAMILY)
        if(NOT cme_other_family STREQUAL cme_family)
          continue()
        endif()
        get_property(cme_other_asked GLOBAL PROPERTY CME_REQUIRED_FEATURES_${cme_other})
        foreach(cme_feature IN LISTS cme_other_asked)
          cme_feature_field(cme_here ${cme_other} ${cme_feature} BUILT_HERE)
          cme_feature_field(cme_since ${cme_other} ${cme_feature} SINCE)
          if(cme_here AND cme_since AND
             "${${package}_VERSION}" VERSION_LESS "${cme_since}")
            message(STATUS
              "cmake-everywhere: ${cme_other}[${cme_feature}] is asked for, "
              "which ${cme_family} has from ${cme_since} on, and the "
              "${package} installed here is ${${package}_VERSION}, so all of "
              "${cme_family} is built here")
            set(${out} FALSE PARENT_SCOPE)
            return()
          endif()
        endforeach()
      endforeach()
    endif()
  endif()

  # A member of it asked for with such a feature is built on its own at the
  # installed version, beside the rest (cme_system_header_members) -- when
  # that version has the feature at all. Boost's interface units are there
  # from 1.89 on: an older installed Boost has no pfr module to build at its
  # version, and building one at a newer version beside it is two versions
  # of one library in one build. Then all of it is built here.
  foreach(feature IN LISTS features)
    cme_feature_field(cme_under ${port} ${feature} DEPENDS)
    foreach(cme_dep IN LISTS cme_under)
      string(REGEX REPLACE "\\[.*$" "" cme_dep "${cme_dep}")
      cme_enabled_features(${cme_dep} cme_dep_features)
      foreach(cme_dep_feature IN LISTS cme_dep_features)
        cme_feature_field(cme_here ${cme_dep} ${cme_dep_feature} BUILT_HERE)
        cme_feature_field(cme_since ${cme_dep} ${cme_dep_feature} SINCE)
        if(cme_here AND cme_since AND "${${package}_VERSION}" VERSION_LESS "${cme_since}")
          message(STATUS
            "cmake-everywhere: ${cme_dep}[${cme_dep_feature}] was asked for, "
            "which ${package} has from ${cme_since} on, and the one "
            "installed here is ${${package}_VERSION}, so all of ${package} "
            "is built here")
          set(${out} FALSE PARENT_SCOPE)
          return()
        endif()
      endforeach()
    endforeach()
  endforeach()

  get_property(said GLOBAL PROPERTY CME_INSTALLED_SAID_${port})
  if(said)
    get_property(has GLOBAL PROPERTY CME_INSTALLED_FEATURES_${port})
    set(present "")
    set(absent "")
    foreach(feature IN LISTS features)
      # One of the ways the copy may be taken, not something it was built
      # with. The copy answers it as a component; there is nothing here to
      # compare against, and nothing to reject it for.
      cme_feature_field(at_use ${port} ${feature} AT_USE)
      if(at_use)
        continue()
      endif()
      if(feature IN_LIST has)
        list(APPEND present "${feature}")
      elseif(feature IN_LIST asked)
        list(JOIN has ", " listed)
        if(NOT listed)
          set(listed "nothing")
        endif()
        message(STATUS
          "cmake-everywhere: the ${package} installed here was built with "
          "${listed}, and this build asked for ${feature}, so it is built "
          "here instead")
        set(${out} FALSE PARENT_SCOPE)
        return()
      else()
        list(APPEND absent "${feature}")
      endif()
    endforeach()
    cme_system_rules_or_build("${out}" "${package}" ${port} "${present}"
                              "${absent}")
    # The helper answered into this scope; the caller is one further out.
    set(${out} "${${out}}" PARENT_SCOPE)
    return()
  endif()
  set(includes "${${package}_INCLUDE_DIRS}")
  if(NOT includes)
    set(includes "${${package}_INCLUDE_DIR}")
  endif()
  set(libraries "${${package}_LIBRARIES}")
  if(NOT libraries)
    set(libraries "${${package}_LIBRARY}")
  endif()
  # What pkg-config found, where pkg-config is who answered.
  #
  # This runs before the answer is taken, and the variables a consumer reads
  # are part of taking it -- so on that path there was nothing here: a port
  # with SYSTEM_CODE had its program compiled with no include path and no
  # library, which fails on the first header and reads as a machine that has
  # nothing. What the asking half found is written down, and this is what it
  # was written down for.
  if(NOT includes)
    get_property(includes GLOBAL PROPERTY CME_PC_TAKE_${port}_INCLUDES)
  endif()
  if(NOT libraries)
    get_property(libraries GLOBAL PROPERTY CME_PC_TAKE_${port}_IMPORTED)
  endif()
  # And arranged the way this port arranges an installed copy, because that
  # is how the consumer will see it. A library whose headers include each
  # other by a spelling the machine does not install them under compiles for
  # a consumer and not for a probe that was handed the bare directory.
  if(COMMAND cme_arrange_${port}_system)
    cmake_language(CALL cme_arrange_${port}_system cme_arranged "${includes}")
    if(cme_arranged)
      list(APPEND includes ${cme_arranged})
    endif()
  endif()
  if(NOT libraries)
    # A config file a distribution ships defines a target and sets no
    # variables, so the target is the only way to link what was found --
    # and a check that links nothing answers no about every symbol.
    #
    # Both names it can be under: what the port promises its consumers, and
    # what upstream calls it, which is the name a config file installed by
    # that upstream defines.
    cme_port_targets(targets ${port})
    cme_port_field(names ${port} LINK_NAMES)
    foreach(pair IN LISTS names)
      if(pair MATCHES "^([^=]+)=")
        list(APPEND targets "${CMAKE_MATCH_1}")
      endif()
    endforeach()
    foreach(target IN LISTS targets)
      if(TARGET ${target})
        list(APPEND libraries ${target})
      endif()
    endforeach()
  endif()
  include(CheckIncludeFile)
  include(CheckSymbolExists)
  include(CheckFunctionExists)
  set(CMAKE_REQUIRED_INCLUDES "${includes}")
  set(CMAKE_REQUIRED_LIBRARIES "${libraries}")
  set(CMAKE_REQUIRED_QUIET TRUE)
  cme_probe_flags(cme_unoptimised)
  string(APPEND CMAKE_REQUIRED_FLAGS " ${cme_unoptimised}")
  # Whether this copy can be linked against at all, before asking what it was
  # built with.
  #
  # A C++ library is compiled against one standard library, and the names it
  # exports carry that: libc++ writes std::__1 into every signature that
  # mentions a std type, libstdc++ does not. A program built the other way
  # links against the entry points whose signatures happen to mention none --
  # which is most of what a feature probe names -- and fails on the rest, at
  # the end, in the consumer's own link.
  #
  # So a port may state a program that uses a std type, and a copy that
  # cannot link it is not a copy this build can use whatever else it has.
  cme_port_field(whole ${port} SYSTEM_CODE)
  if(whole)
    # try_compile rather than check_cxx_source_compiles, for one reason: the
    # output. A program that does not build says why, and the reason is not
    # always the one that was expected -- a missing header reads nothing like
    # an undefined symbol, and a message that names a cause it did not
    # observe is worse than no message.
    try_compile(cme_usable
      SOURCE_FROM_VAR "cme_${port}_usable.cc" whole
      LINK_LIBRARIES ${libraries}
      COMPILE_DEFINITIONS ${cme_unoptimised}
      CMAKE_FLAGS "-DINCLUDE_DIRECTORIES=${includes}"
      OUTPUT_VARIABLE cme_usable_output)
    if(NOT cme_usable)
      message(STATUS
        "cmake-everywhere: a program of this build's own does not build "
        "against the ${package} installed here, so it is built here instead")
      # The error lines, and the include chain that leads to the first of
      # them.
      #
      # "type_traits:897: expected unqualified-id" says what the compiler
      # could not parse and nothing about why, and the why here was that the
      # header came from one standard library while its configuration came
      # from another. What answers that is the "In file included from" lines
      # above the error, which name every file on the way in and where each
      # was found -- so they are printed too, and only for the first error,
      # because after that they repeat.
      string(REPLACE "\n" ";" cme_usable_lines "${cme_usable_output}")
      set(cme_shown 0)
      set(cme_chain "")
      foreach(cme_line IN LISTS cme_usable_lines)
        if(cme_line MATCHES "^ *(In file included from|from )")
          list(APPEND cme_chain "${cme_line}")
          continue()
        endif()
        if(cme_line MATCHES "(error|Error|undefined reference)")
          foreach(cme_step IN LISTS cme_chain)
            message(STATUS "    ${cme_step}")
          endforeach()
          set(cme_chain "")
          message(STATUS "    ${cme_line}")
          math(EXPR cme_shown "${cme_shown} + 1")
          if(cme_shown GREATER_EQUAL 4)
            break()
          endif()
        endif()
      endforeach()
      set(${out} FALSE PARENT_SCOPE)
      return()
    endif()
  endif()
  set(present "")
  set(absent "")
  foreach(feature IN LISTS features)
    set(have TRUE)
    cme_feature_field(headers ${port} ${feature} SYSTEM_HEADERS)
    foreach(header IN LISTS headers)
      string(MAKE_C_IDENTIFIER "cme_${package}_${header}" variable)
      check_include_file("${header}" ${variable})
      if(NOT ${variable})
        message(STATUS
          "cmake-everywhere: the system ${package} has no ${header}, so it "
          "was not built with ${feature}")
        set(have FALSE)
      endif()
    endforeach()
    # "symbol:header" looks for a symbol the way a program would use it,
    # through the header that declares it. A bare "symbol" looks for it in
    # the library alone -- which is the question when the declaration is
    # somewhere a check cannot reach: glfwGetX11Display is declared in
    # glfw3native.h behind a macro, and that header includes Xlib.h, so
    # asking for it through a header asks the machine for X11's headers
    # rather than about the library that was found.
    cme_feature_field(symbols ${port} ${feature} SYSTEM_SYMBOLS)
    foreach(pair IN LISTS symbols)
      if(pair MATCHES "^([^:]+):(.+)$")
        set(symbol "${CMAKE_MATCH_1}")
        set(header "${CMAKE_MATCH_2}")
      else()
        set(symbol "${pair}")
        set(header "")
      endif()
      string(MAKE_C_IDENTIFIER "cme_${package}_${symbol}" variable)
      if(header)
        check_symbol_exists("${symbol}" "${header}" ${variable})
      else()
        check_function_exists("${symbol}" ${variable})
      endif()
      if(NOT ${variable})
        message(STATUS
          "cmake-everywhere: the system ${package} has no ${symbol}, "
          "so it was not built with ${feature}")
        set(have FALSE)
      endif()
    endforeach()
    # A program that uses the feature, compiled and linked against what was
    # found. This is the only question that can be put to a C++ library whose
    # build settings are not written down anywhere: a header is there whether
    # or not the feature was built, and a mangled name is not something
    # check_function_exists can look for, but a program that calls the
    # entry point either links or does not.
    cme_feature_field(code ${port} ${feature} SYSTEM_CODE)
    if(code)
      include(CheckCXXSourceCompiles)
      string(MAKE_C_IDENTIFIER "cme_${package}_${feature}_linked" variable)
      check_cxx_source_compiles("${code}" ${variable})
      if(NOT ${variable})
        message(STATUS
          "cmake-everywhere: a program using ${feature} does not link "
          "against the ${package} installed here, so it was not built with "
          "it")
        set(have FALSE)
      endif()
    endif()
    if(NOT headers AND NOT symbols AND NOT code)
      message(STATUS
        "cmake-everywhere: nothing says whether the ${package} installed "
        "here has ${feature}; it is taken at its word")
    endif()
    if(have)
      list(APPEND present "${feature}")
    elseif(feature IN_LIST asked)
      # Asked for, so this is the wrong copy and there is nothing to weigh.
      message(STATUS
        "cmake-everywhere: ${feature} was asked for, so the ${package} "
        "installed here is not used")
      set(${out} FALSE PARENT_SCOPE)
      return()
    else()
      list(APPEND absent "${feature}")
    endif()
  endforeach()
  cme_system_rules_or_build("${out}" "${package}" ${port} "${present}"
                            "${absent}")
  set(${out} "${${out}}" PARENT_SCOPE)
endfunction()

# Most distributions ship a .pc file and no CMake config at all, and CMake
# has no FindOgg, FindVorbis, FindFLAC or FindSndFile of its own. So a
# find_package for any of them fails on a machine that has the library
# installed, and the port would be built for nothing. A port that says
# SYSTEM_PKGCONFIG names the modules to ask pkg-config for instead, and the
# target each one answers to. Every entry has to be found, because a library
# that is there in parts is not there; several names in one entry, separated
# by |, are one library under different names and the first that answers is
# the answer.
function(cme_try_pkgconfig found port package version exact)
  set(${found} FALSE PARENT_SCOPE)
  cme_port_field(mapping ${port} SYSTEM_PKGCONFIG)
  if(NOT mapping)
    return()
  endif()
  find_package(PkgConfig QUIET)
  if(NOT PKG_CONFIG_FOUND)
    return()
  endif()

  set(index 0)
  set(aliases "")
  set(includes "")
  set(imported "")
  foreach(pair IN LISTS mapping)
    # "module:Namespace::target", split at the first colon because the
    # target name has two of its own.
    if(pair MATCHES "^([^:]+):(.+)$")
      set(module "${CMAKE_MATCH_1}")
      set(alias "${CMAKE_MATCH_2}")
    else()
      set(module "${pair}")
      set(alias "")
    endif()
    # Several modules in one entry, separated by |, are the same library
    # under different names: sd-bus is carried by basu, by libelogind and
    # by libsystemd, and a machine that has any one of them has it. They
    # are asked about in the order the port wrote them, and the first one
    # that answers is the answer -- which is how a port names the smallest
    # of them first and the largest last.
    string(REPLACE "|" ";" alternatives "${module}")
    set(prefix CME_PC_${port}_${index})
    set(${prefix}_FOUND FALSE)
    foreach(alternative IN LISTS alternatives)
      set(query "${alternative}")
      if(version AND index EQUAL 0)
        if(exact)
          set(query "${alternative} = ${version}")
        else()
          set(query "${alternative} >= ${version}")
        endif()
      endif()
      pkg_check_modules(${prefix} QUIET IMPORTED_TARGET GLOBAL "${query}")
      if(${prefix}_FOUND)
        break()
      endif()
    endforeach()
    if(NOT ${prefix}_FOUND)
      return()
    endif()
    if(alias)
      list(APPEND aliases "${alias}")
    endif()
    list(APPEND includes ${${prefix}_INCLUDE_DIRS})
    list(APPEND imported "PkgConfig::${prefix}")
    math(EXPR index "${index} + 1")
  endforeach()

  string(TOUPPER "${package}" upper)
  list(REMOVE_DUPLICATES includes)

  # Found, and not yet taken.
  #
  # What pkg-config answered still has to be asked whether it has the
  # features this build wants, and that question is asked with the variables
  # below -- so they are set, and the things that cannot be taken back are
  # not. Aliasing Skia::skia to the machine's copy here meant that a copy
  # which then failed the feature check was still what every consumer
  # linked, while the port was built beside it and used by nobody: two
  # Skias in one program, one of them compiled for nothing.
  #
  # Names that belong to the port -- the alias, the version it provides, the
  # line in the report, the port's own word about an installed copy -- are
  # given in cme_take_pkgconfig, which runs when the answer is taken.
  cme_export_variable(${package} ${package}_FOUND TRUE)
  cme_export_variable(${package} ${upper}_FOUND TRUE)
  cme_export_variable(${package} ${upper}_LIBRARIES "${imported}")
  cme_export_variable(${package} ${upper}_LIBRARY "${imported}")
  cme_export_variable(${package} ${upper}_INCLUDE_DIRS "${includes}")
  cme_export_variable(${package} ${upper}_INCLUDE_DIR "${includes}")
  cme_export_variable(${package} ${upper}_VERSION "${CME_PC_${port}_0_VERSION}")
  # pkg_check_modules is a macro, so what it set is in this function and
  # nowhere else: the half of this that runs later reads it from here.
  set_property(GLOBAL PROPERTY CME_PC_TAKE_${port}_VERSION
               "${CME_PC_${port}_0_VERSION}")
  set_property(GLOBAL PROPERTY CME_PC_TAKE_${port}_ALIASES "${aliases}")
  set_property(GLOBAL PROPERTY CME_PC_TAKE_${port}_IMPORTED "${imported}")
  set_property(GLOBAL PROPERTY CME_PC_TAKE_${port}_INCLUDES "${includes}")
  set(${found} TRUE PARENT_SCOPE)
endfunction()

# The other half: what is done once the machine's copy is the answer.
function(cme_take_pkgconfig port package)
  # Marked, for what is written about it later: a meson project built
  # against it reads the machine's own .pc, not one written here.
  set_property(GLOBAL PROPERTY CME_FROM_MACHINE_${port} TRUE)
  get_property(aliases GLOBAL PROPERTY CME_PC_TAKE_${port}_ALIASES)
  get_property(imported GLOBAL PROPERTY CME_PC_TAKE_${port}_IMPORTED)
  get_property(includes GLOBAL PROPERTY CME_PC_TAKE_${port}_INCLUDES)
  get_property(found_version GLOBAL PROPERTY CME_PC_TAKE_${port}_VERSION)
  set(index 0)
  foreach(alias IN LISTS aliases)
    list(GET imported ${index} target)
    if(NOT TARGET ${alias})
      add_library(${alias} ALIAS ${target})
    endif()
    math(EXPR index "${index} + 1")
  endforeach()
  string(TOUPPER "${package}" upper)
  if(aliases)
    cme_export_variable(${package} ${upper}_LIBRARIES "${aliases}")
    cme_export_variable(${package} ${upper}_LIBRARY "${aliases}")
  endif()
  set_property(GLOBAL PROPERTY CME_PROVIDED_VERSION_${package}
               "${found_version}")
  cme_note_decision("${package}" "pkg-config" "${found_version}")

  # What the port has to say about the machine's copy.
  #
  # cme_adapt_<port> is about a tree this build fetched and is not called
  # for a library that was already there -- there is nothing to adapt. But
  # an installed library can still be arranged differently from what a
  # consumer writes, and the port is the only place that knows: an entry
  # that names several modules means one of them answered, and they do not
  # all install their headers under the same name.
  if(COMMAND cme_adapt_${port}_system)
    cmake_language(CALL cme_adapt_${port}_system "${includes}" "${imported}")
  endif()
endfunction()

# What a project changes in a library it did not write.
#
# Sometimes a library is wrong about the machine and says so in code rather
# than in an option: mpg123 asks CMake whether the host has a floating point
# unit and compiles for the answer, in a cross build, from a query that
# looks at the wrong machine and answers no on aarch64. Nothing a port can
# pass fixes a line that runs unconditionally.
#
# So a port may carry patches, beside it, and they are applied to the tree
# after it is fetched. Three things make that safe to do in a cache several
# projects share:
#
# The patches are part of what the port is, so what they produce is kept
# under a different name in the store -- cme_identity_key reads every file
# beside the port, and a patch is one.
#
# The tree records what was applied to it. A tree patched by one set and
# then asked for by a build carrying another is not quietly re-patched: it
# stops, because the answer to "what is in this directory" would otherwise
# depend on which build ran first.
#
# And a patch that does not apply is an error rather than a warning. A
# library that moved on is a port that has to be looked at.
# The patches a port carries -- its own, and those of the features that are
# on -- found beside whichever file named them, and each one's digest.
function(cme_port_patches port out_files out_digests)
  cme_port_field(patches ${port} PATCHES)
  # And whatever a feature that is on carries. A patch is how a library is
  # told something its own build has no option for -- openal-soft has no
  # switch for using the fmt this build has instead of the copy in its tree
  # -- and that is a property of the feature, not of the library: applied
  # when it is asked for and not otherwise.
  cme_enabled_features(${port} enabled)
  foreach(feature IN LISTS enabled)
    cme_feature_field(extra ${port} ${feature} PATCHES)
    list(APPEND patches ${extra})
  endforeach()
  if(NOT patches)
    set(${out_files} "" PARENT_SCOPE)
    set(${out_digests} "" PARENT_SCOPE)
    return()
  endif()
  # Beside whichever file named it. A port declared in two places -- an
  # overlay that says where the sources are, then the registry that says
  # what the library carries -- kept only the first directory, and a patch
  # the second one named was looked for beside the first.
  get_property(port_dirs GLOBAL PROPERTY CME_PORT_${port}_DIRS)
  set(digests "")
  set(files "")
  foreach(name IN LISTS patches)
    set(file "")
    if(IS_ABSOLUTE "${name}")
      set(file "${name}")
    else()
      foreach(port_dir IN LISTS port_dirs)
        if(EXISTS "${port_dir}/${name}")
          set(file "${port_dir}/${name}")
          break()
        endif()
      endforeach()
    endif()
    if(NOT file OR NOT EXISTS "${file}")
      list(JOIN port_dirs ", " looked)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} says it carries the patch ${name}, and "
        "there is no such file beside any of the places it was declared: "
        "${looked}")
    endif()
    file(SHA256 "${file}" digest)
    list(APPEND files "${file}")
    list(APPEND digests "${digest}")
  endforeach()
  set(${out_files} "${files}" PARENT_SCOPE)
  set(${out_digests} "${digests}" PARENT_SCOPE)
endfunction()

function(cme_apply_patches port source)
  cme_port_patches(${port} files digests)
  if(NOT files)
    return()
  endif()
  foreach(digest IN LISTS digests)
    cme_lock_fact("${port}" "patch" "${digest}")
  endforeach()
  list(JOIN digests " " applied)

  set(marker "${source}/.cme-patched")
  if(EXISTS "${marker}")
    file(READ "${marker}" already)
    string(STRIP "${already}" already)
    if(already STREQUAL applied)
      return()
    endif()
    message(FATAL_ERROR
      "cmake-everywhere: ${source} was patched by another set of patches "
      "than the ones ${port} carries now. That directory is shared between "
      "builds, so it is not patched again: remove it and configure again.")
  endif()

  # A program of the machine building, not of the one built for: looked for
  # outside a cross build's sysroot -- a toolchain file that keeps programs to
  # its find root (CMAKE_FIND_ROOT_PATH_MODE_PROGRAM ONLY) hid /usr/bin/patch.
  # Where there is no patch, git applies them as well.
  find_program(CME_PATCH NAMES patch NO_CMAKE_FIND_ROOT_PATH)
  set(apply "")
  if(CME_PATCH)
    set(apply "${CME_PATCH}" -p1 --forward -i)
  else()
    if(NOT GIT_EXECUTABLE)
      find_package(Git QUIET BYPASS_PROVIDER)
    endif()
    if(GIT_EXECUTABLE)
      set(apply "${GIT_EXECUTABLE}" apply -p1 --whitespace=nowarn)
    endif()
  endif()
  if(NOT apply)
    message(FATAL_ERROR
      "cmake-everywhere: ${port} carries patches and there is neither a patch "
      "program nor git here to apply them with (looked for patch on the PATH "
      "and the system's program directories, outside any sysroot: set "
      "CME_PATCH to one)")
  endif()
  foreach(file IN LISTS files)
    execute_process(COMMAND ${apply} "${file}"
                    WORKING_DIRECTORY "${source}"
                    RESULT_VARIABLE code
                    OUTPUT_VARIABLE output ERROR_VARIABLE output)
    if(NOT code EQUAL 0)
      message(FATAL_ERROR
        "cmake-everywhere: ${file} does not apply to ${source}\n${output}")
    endif()
    get_filename_component(shown "${file}" NAME)
    message(STATUS "cmake-everywhere: ${port} is patched by ${shown}")
  endforeach()
  file(WRITE "${marker}" "${applied}\n")
endfunction()

# What a library says about itself, out of its own tree.
#
# This is the port, as far as the library is concerned: its version, its
# licence, its features, what it needs. Read after fetching and before
# anything is decided, because a consumer is only expected to know two things
# about a library nobody has ported -- its name, and where it is.
function(cme_source_ports port source)
  if(NOT CME_SOURCE_PORTS OR NOT source)
    return()
  endif()
  foreach(name "cme-port.cmake" "cme-ports.cmake" ".cme/port.cmake"
               ".cme/ports.cmake")
    set(file "${source}/${name}")
    if(NOT EXISTS "${file}")
      continue()
    endif()
    get_property(read GLOBAL PROPERTY CME_READ_PORTS)
    if("${file}" IN_LIST read)
      continue()
    endif()
    set_property(GLOBAL APPEND PROPERTY CME_READ_PORTS "${file}")
    get_filename_component(directory "${file}" DIRECTORY)
    set_property(GLOBAL PROPERTY CME_PORT_ORIGIN "the ${port} library itself")
    set_property(GLOBAL PROPERTY CME_PORT_DIRECTORY "${directory}")
    set_property(GLOBAL PROPERTY CME_PORT_FILE "${file}")
    set_property(GLOBAL PROPERTY CME_READING_FOR "${port}")
    include("${file}")
    set_property(GLOBAL PROPERTY CME_READING_FOR "")
    set_property(GLOBAL PROPERTY CME_PORT_ORIGIN "")
    set_property(GLOBAL PROPERTY CME_PORT_DIRECTORY "")
    set_property(GLOBAL PROPERTY CME_PORT_FILE "")
    message(STATUS "cmake-everywhere: ${port} carries ${name}")
  endforeach()
endfunction()

# Everything a port says it needs, asked for. Asked again once a library has
# described itself, because that is when a library nobody had ported says
# what it needs.
# Whether the copy installed here is refused for being another revision than
# the one this build pins -- the same test cme_system_allowed makes.
function(cme_installed_copy_refused out port)
  set(${out} FALSE PARENT_SCOPE)
  cme_port_field(pinned ${port} GIT_TAG)
  get_property(installed_revision GLOBAL PROPERTY CME_INSTALLED_REVISION_${port})
  get_property(installed_said GLOBAL PROPERTY CME_INSTALLED_SAID_${port})
  string(LENGTH "${pinned}" pinned_length)
  if(pinned_length EQUAL 40 AND pinned MATCHES "^[0-9a-f]+$" AND
     installed_said AND NOT installed_revision STREQUAL pinned)
    set(${out} TRUE PARENT_SCOPE)
  endif()
endfunction()

# What a port depends on, as far as this build is concerned.
#
# What an installed description says the library needs is what that copy
# needed. Where the copy is refused for being another revision, the tree
# built instead is not that copy, and it asks for what it needs itself when
# it is read. Taken at its word, an old skiff's "skia[png,jpeg,freetype]" had
# the machine's Skia taken for those alone, before the skiff being built
# asked for gif -- and the copy already taken was the answer to that too; a
# need the old copy had and the new one has not stopped the build outright.
function(cme_port_depends out port)
  cme_port_field(depends ${port} DEPENDS)
  # Whichever way the system said it: as the description's DEPENDS, or as
  # cme_port_needs, which is how an installed library writes down what it
  # asked for while it was built.
  get_property(from_system GLOBAL PROPERTY CME_PORT_${port}_DEPENDS_SYSTEM)
  set(set_aside "")
  foreach(spec IN LISTS from_system)
    if(spec IN_LIST depends)
      list(APPEND set_aside "${spec}")
    endif()
  endforeach()
  if(set_aside)
    cme_installed_copy_refused(refused ${port})
    if(refused)
      list(REMOVE_ITEM depends ${set_aside})
      get_property(said GLOBAL PROPERTY CME_DEPENDS_SET_ASIDE_${port})
      if(NOT said)
        list(REMOVE_DUPLICATES set_aside)
        list(JOIN set_aside ", " listed)
        message(STATUS
          "cmake-everywhere: ${port} depends on ${listed} as the copy "
          "installed here said, and that copy is not the one built; the tree "
          "built asks for its own")
        set_property(GLOBAL PROPERTY CME_DEPENDS_SET_ASIDE_${port} TRUE)
      endif()
    endif()
  endif()
  set(${out} "${depends}" PARENT_SCOPE)
endfunction()

function(cme_resolve_depends port)
  cme_enabled_features(${port} features)
  cme_port_depends(depends ${port})
  foreach(feature IN LISTS features)
    cme_feature_field(extra ${port} ${feature} DEPENDS)
    list(APPEND depends ${extra})
  endforeach()
  foreach(spec IN LISTS depends)
    cme_split_requirement("${spec}" dep wanted wanted_features)
    cme_port_field(names ${dep} PROVIDES)
    if(NOT names)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} needs ${dep}, and nothing has declared a "
        "port called that.")
    endif()
    list(GET names 0 first)
    # Through this and not through find_package: where a provider is
    # installed the two are the same call, and where none is -- a library
    # resolving its own dependencies inside somebody else's build -- a plain
    # find_package walks straight past everything here and looks for a config
    # file that was never installed.
    if(wanted_features)
      cme_find_package(${first} ${wanted} QUIET REQUIRED
                       COMPONENTS ${wanted_features})
    else()
      cme_find_package(${first} ${wanted} QUIET REQUIRED)
    endif()
  endforeach()
endfunction()

function(cme_store_hit out port package version features)
  set(${out} FALSE PARENT_SCOPE)
  if(CME_FETCH_ONLY OR CME_LOCK_ALL)
    return()
  endif()
  cme_store_entry(entry ${port} "${version}")
  if(NOT entry OR NOT EXISTS "${entry}/complete"
     OR NOT EXISTS "${entry}/use.cmake")
    return()
  endif()
  # Read before it is believed: the entry checks the directories it was kept
  # beside and stops before defining anything if one of them is gone.
  set(CME_STORE_INCOMPLETE FALSE)
  include("${entry}/use.cmake")
  if(CME_STORE_INCOMPLETE)
    message(STATUS
      "cmake-everywhere: ${port} ${version} is in the store and not usable "
      "here, so it is built")
    return()
  endif()
  message(STATUS "cmake-everywhere: ${port} ${version} is already built")
  cme_store_differences("${entry}")
  set_property(GLOBAL PROPERTY CME_BUILT_FEATURES_${port} "${features}")
  set_property(GLOBAL PROPERTY CME_PROVIDED_VERSION_${package} "${version}")
  cme_note_decision("${port}" "store" "${version}")
  set(${out} TRUE PARENT_SCOPE)
endfunction()

# Builds one port and everything it needs. Called from the provider, so the
# nested find_package() calls the port's own CMakeLists makes come back
# through the provider and are answered from what is already here.
function(cme_build_port port package version exact)
  get_property(done GLOBAL PROPERTY CME_BUILT_${port})
  if(done)
    return()
  endif()
  # Marked before the dependencies rather than after: a port that ends up
  # needing itself would otherwise never stop.
  set_property(GLOBAL PROPERTY CME_BUILT_${port} TRUE)

  cme_check_closed_rules(${port})
  cme_enabled_features(${port} features)
  if(features)
    list(JOIN features ", " listed)
    message(STATUS "cmake-everywhere: ${port} with ${listed}")
  endif()

  cme_resolve_depends(${port})

  cme_port_field(source_subdir ${port} SOURCE_SUBDIR)
  cme_port_field(overlay ${port} OVERLAY)
  cme_port_field(options ${port} OPTIONS)
  cme_port_field(port_version ${port} VERSION)
  cme_port_field(port_tag ${port} GIT_TAG)

  # A version asked for is a version the port has to be able to produce.
  # Building 1.3.5 because that is what the port happens to pin, while
  # something asked for 1.4, is the kind of quiet wrong answer that turns up
  # much later as a missing symbol.
  cme_port_field(pinned ${port} VERSION)
  cme_effective_version(${port} port_version)
  get_property(listed GLOBAL PROPERTY CME_PORT_${port}_VERSIONS)
  if(listed AND NOT port_version IN_LIST listed)
    list(JOIN listed ", " available)
    message(FATAL_ERROR
      "cmake-everywhere: ${port} ${port_version} is not one of the versions "
      "this port has an archive and a digest for. It has: ${available}")
  endif()
  get_property(installed_version GLOBAL PROPERTY
               CME_PORT_${port}_VERSION_INSTALLED)
  if(listed)
    # A listed version is fetched and checked, so there is no tag to work out.
  elseif(NOT port_version VERSION_EQUAL pinned)
    cme_port_field(template ${port} GIT_TAG_TEMPLATE)
    if(NOT template AND installed_version AND port_tag)
      # The version came from a copy installed on this machine and something
      # wants more than that copy is. That the copy will not do is why we are
      # here; it says nothing about the library, and a tag was given. So it
      # is fetched, and what it turns out to be is checked afterwards against
      # what the library says it is.
      message(STATUS
        "cmake-everywhere: the ${port} installed here is ${pinned} and "
        "${port_version} is wanted, so ${port_tag} is fetched instead")
    elseif(NOT template)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} is pinned at ${pinned} and something needs "
        "${port_version}, but the port does not say how a version becomes a "
        "tag. Add GIT_TAG_TEMPLATE to registry/${port}/port.cmake.")
    endif()
    if(template)
      string(REPLACE "." "_" underscored "${port_version}")
      string(REPLACE "." "-" dashed "${port_version}")
      string(REPLACE "@VERSION@" "${port_version}" port_tag "${template}")
      string(REPLACE "@VERSION_UNDERSCORE@" "${underscored}" port_tag
             "${port_tag}")
      string(REPLACE "@VERSION_DASH@" "${dashed}" port_tag "${port_tag}")
      message(STATUS
        "cmake-everywhere: ${port} at ${port_version} rather than the pinned "
        "${pinned}")
    endif()
  endif()
  if(version AND port_version VERSION_LESS version)
    # An installed port was written by a copy of the library, and a copy is
    # one version built one way. That it cannot give what is asked for means
    # the copy cannot, and says nothing about the library.
    get_property(described GLOBAL PROPERTY CME_PORT_${port}_ORIGIN)
    set(aside "")
    if(described MATCHES "^the system")
      set(aside
          "\nThat description came from a copy of the library installed on "
          "this machine, which is one version built one way. Add "
          "GIT_TAG_TEMPLATE to say how a version of it becomes a tag, or "
          "declare the port in this project.")
    endif()
    message(FATAL_ERROR
      "cmake-everywhere: something asks for ${package} ${version} and ${port} "
      "resolved to ${port_version}.${aside}")
  endif()
  if(exact AND NOT port_version VERSION_EQUAL version)
    message(FATAL_ERROR
      "cmake-everywhere: ${package} was asked for as exactly ${version} and "
      "the ${port} port is ${port_version}.")
  endif()
  set_property(GLOBAL PROPERTY CME_PROVIDED_VERSION_${package}
               "${port_version}")

  # EXCLUDE_FROM_ALL: "Any install rules defined in the subdirectory or below
  # will be ignored when installing the parent directory." A dependency this
  # registry built is part of the consumer's build, not part of what the
  # consumer installs -- and a project whose install(EXPORT) names a target
  # from another port would otherwise fail at generate time, because that
  # target is in no export set of its own.
  #
  # SYSTEM: their headers are not yours, so their warnings are not yours.
  set(arguments NAME ${port} EXCLUDE_FROM_ALL YES SYSTEM YES)
  # A checkout somebody else made, named by whoever knows where it is.
  #
  # This is what a build with no network is given: flatpak-builder fetches
  # every library into a directory of its own and a generated overlay says
  # which. Nothing is fetched here then, and the coordinates the registry
  # carries are not consulted -- they describe where this would have come
  # from, and it has come from somewhere.
  cme_port_field(source_dir ${port} SOURCE_DIR)
  if(source_dir AND NOT IS_DIRECTORY "${source_dir}")
    message(FATAL_ERROR
      "cmake-everywhere: ${port} says its sources are in ${source_dir}, and "
      "there is no such directory.")
  endif()
  if(source_dir)
    list(APPEND arguments SOURCE_DIR "${source_dir}")
  elseif(listed)
    get_property(url GLOBAL PROPERTY CME_SOURCE_${port}_${port_version}_URL)
    get_property(hash GLOBAL PROPERTY CME_SOURCE_${port}_${port_version}_HASH)
    list(APPEND arguments URL "${url}" URL_HASH "${hash}")
  else()
    foreach(field GIT_REPOSITORY GITHUB_REPOSITORY GITLAB_REPOSITORY
                  URL URL_HASH GIT_SHALLOW)
      cme_port_field(value ${port} ${field})
      if(value)
        list(APPEND arguments ${field} "${value}")
      endif()
    endforeach()
    if(port_tag)
      list(APPEND arguments GIT_TAG "${port_tag}")
      # One commit rather than every commit, unless the port said
      # otherwise. Nothing here reads a library's history: what is wanted is
      # the tree at one revision, and Boost is a hundred and fifty
      # repositories of history that is downloaded, written to disk and
      # never opened.
      #
      # Only for a name -- a tag or a branch. A raw commit can be fetched
      # shallowly from a server that allows it and not from one that does
      # not, and a clone that fails is worse than a clone that is large.
      cme_port_field(shallow ${port} GIT_SHALLOW)
      if(NOT shallow AND NOT port_tag MATCHES "^[0-9a-f][0-9a-f][0-9a-f][0-9a-f]+$")
        list(APPEND arguments GIT_SHALLOW ON)
      endif()
    endif()
  endif()
  if(port_version AND NOT source_dir)
    list(APPEND arguments VERSION "${port_version}")
  endif()
  cme_port_field(gn_targets ${port} GN_TARGETS)
  if(overlay OR gn_targets)
    # Nothing is configured from the upstream tree. Either it has no CMake at
    # all and the overlay in this registry is the project that builds it, or
    # it is a GN project and GN is asked to describe it.
    list(APPEND arguments DOWNLOAD_ONLY YES)
  else()
    if(source_subdir)
      list(APPEND arguments SOURCE_SUBDIR "${source_subdir}")
    endif()
    if(options)
      list(APPEND arguments OPTIONS ${options})
    endif()
  endif()
  foreach(feature IN LISTS features)
    cme_feature_field(extra ${port} ${feature} OPTIONS)
    if(extra AND NOT overlay AND NOT gn_targets)
      list(APPEND arguments OPTIONS ${extra})
    endif()
    list(APPEND options ${extra})
  endforeach()
  if(CME_OPTIONS_${port})
    list(APPEND arguments OPTIONS ${CME_OPTIONS_${port}})
    list(APPEND options ${CME_OPTIONS_${port}})
  endif()

  # EXCLUDE_FROM_ALL stops a dependency's install rules from running, but
  # CMake still checks an install(EXPORT) while generating, and one that names
  # a target from another port fails there over an install that was never
  # going to happen. Several projects take the same four switches -- zlib
  # started it and libpng and freetype followed -- and a project that has
  # never heard of them ignores them.
  if(NOT CME_COMPILER_CACHE STREQUAL "OFF")
    set(CMAKE_C_COMPILER_LAUNCHER "${CME_COMPILER_CACHE}")
    set(CMAKE_CXX_COMPILER_LAUNCHER "${CME_COMPILER_CACHE}")
  endif()

  # A port is an archive, and it is compiled so that it can go into anything.
  #
  # Not because static is better, but because that is the only shape this can
  # keep and hand back: a store entry is archives, and a shared library is a
  # file that has to be found again at run time by something that installs
  # it, which this does not do. Some libraries decide otherwise for
  # themselves -- libzip turns BUILD_SHARED_LIBS on in its own CMakeLists --
  # so it is said here rather than left to each of them.
  #
  # Position independent whatever the consumer is doing, since a consumer
  # that is building a shared library out of these needs it and one that is
  # not loses nothing by it. Without it the answer is a relocation error from
  # the linker naming a symbol in zlib, which says nothing about any of this.
  set(BUILD_SHARED_LIBS OFF)
  set(CMAKE_POSITION_INDEPENDENT_CODE ON)

  # A dependency's tests are not the consumer's, and they are not merely
  # unwanted: a library's test directory is written for the build its authors
  # run it in, so it reaches for modules that live in that build. Boost.Locale
  # includes BoostTestJamfile, which is in the superproject nobody added here,
  # and the error is about a missing CMake module rather than about anything
  # to do with the library being built.
  #
  # A normal variable, so it stands for the trees added below and leaves the
  # consumer's own testing exactly as the consumer set it.
  set(BUILD_TESTING OFF)

  set(SKIP_INSTALL_ALL ON)
  set(SKIP_INSTALL_HEADERS ON)
  set(SKIP_INSTALL_LIBRARIES ON)
  set(SKIP_INSTALL_FILES ON)

  # Read by cmake_minimum_required in the tree about to be added. A normal
  # variable, so it reaches that tree and stops at the end of this call.
  cme_port_field(policy ${port} POLICY_MINIMUM)
  if(NOT policy)
    set(policy "${CME_POLICY_VERSION_MINIMUM}")
  endif()
  if(policy)
    set(CMAKE_POLICY_VERSION_MINIMUM "${policy}")
  endif()

  # Built before, with everything the same: no fetch, no configure, no
  # compiling. The entry says what the library is and where its archives are.
  #
  # Asked twice, because a library that describes itself is described after
  # it has been fetched, and what it says is part of what it is. The first
  # ask is what keeps a build with a warm store from downloading anything at
  # all; the second is for a port that was only a name and a URL until the
  # tree arrived.
  cme_store_hit(hit ${port} "${package}" "${port_version}" "${features}")
  if(hit)
    return()
  endif()

  if(CME_LOCK AND NOT DEFINED GIT_EXECUTABLE)
    find_package(Git QUIET BYPASS_PROVIDER)
  endif()
  cme_port_field(external ${port} EXTERNAL)
  cme_port_field(imported ${port} IMPORT)
  cme_port_field(configure ${port} CONFIGURE)
  cme_port_field(source_only ${port} SOURCE_ONLY)
  # Which machine the result of this port is for. Unset means the one this
  # build is aimed at, which is what a library is; "build" means the one
  # doing the building, which is what a tool the build runs is.
  cme_port_field(machine ${port} MACHINE)
  # Fetched and no more. What a library says about itself is in the tree, and
  # nothing can be decided about the library before it has been read -- which
  # means the tree cannot be configured by the same call that brings it.
  list(APPEND arguments DOWNLOAD_ONLY YES)

  # Asked here rather than earlier: a port with nowhere to fetch from is
  # a perfectly good port for a library the system has, or one that is
  # already in the store. It is a problem at the moment of fetching.
  #
  # A port can describe a library without saying where it is -- a library
  # describing itself has no business claiming a URL. That is fine until
  # something has to fetch it, which is here.
  cme_port_field(sources_inside ${port} SOURCE_FROM)
  # A port whose sources are already on this machine needs no coordinates:
  # SOURCE_DIR is where they are, and where they would have come from is a
  # question nobody is asking. A build with no network is exactly this case,
  # and it was told that nothing says where the library comes from while
  # holding the library.
  if(NOT listed AND NOT sources_inside AND NOT source_dir)
    set(coordinates FALSE)
    foreach(field GIT_REPOSITORY GITHUB_REPOSITORY GITLAB_REPOSITORY URL)
      cme_port_field(value ${port} ${field})
      if(value)
        set(coordinates TRUE)
      endif()
    endforeach()
    if(NOT coordinates)
      get_property(origin GLOBAL PROPERTY CME_PORT_${port}_ORIGIN)
      message(FATAL_ERROR
        "cmake-everywhere: ${package} has to be built, and nothing says "
        "where ${port} comes from. The port was declared by ${origin}, which "
        "described the library without claiming to know where it is -- that "
        "is the right thing for a library to do about itself. Whoever wants "
        "it from source says where:\n"
        "  cme_port_source(${port} GIT_REPOSITORY <url> GIT_TAG <tag>)")
    endif()
  endif()
  cme_source_from(inside ${port})
  if(inside)
    set(${port}_SOURCE_DIR "${inside}")
    set(${port}_BINARY_DIR "${CMAKE_BINARY_DIR}/_cme/${port}")
    cme_lock_fact("${port}" "source" "inside ${port_version}")
  else()
    # Offline, and this one would have to be fetched. Said here rather than
    # at the top of this file, because a build with no network is not
    # necessarily a build with a cache: one that hands every library over as
    # a directory has nothing to fetch and nothing to read a cache from.
    # What FetchContent says when it is disconnected and has nothing is
    # about a directory it wanted, and names neither the library nor the
    # reason.
    if(CME_OFFLINE AND NOT source_dir AND NOT CPM_SOURCE_CACHE)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} would have to be fetched and this build "
        "is offline. Either say where its sources are -- a port with "
        "SOURCE_DIR, or an overlay that declares one -- or say where a "
        "cache of fetched sources is, with -DCME_SOURCES=/path.")
    endif()
    # Patched sources are kept apart from the same sources patched another
    # way: CPM names a cached directory by what it was fetched with alone,
    # and a port whose patches changed found the directory patched by the
    # old ones -- which, shared between builds, is not patched again. The
    # patches' digests go into the name.
    cme_port_patches(${port} patch_files patch_digests)
    if(patch_digests AND NOT source_dir)
      set(origin ${arguments})
      list(SORT origin)
      string(SHA1 cache_key "${origin};${patch_digests}")
      string(SUBSTRING "${cache_key}" 0 12 cache_key)
      list(APPEND arguments CUSTOM_CACHE_KEY "p${cache_key}")
    endif()
    CPMAddPackage(${arguments})
  endif()
  set_property(GLOBAL PROPERTY CME_TREE_${port} "${${port}_SOURCE_DIR}")
  # Patched where the library is, which is not always where its sources were
  # fetched to. A port that says its sources are a directory inside another
  # port's is handed the other port's root here, and the directory is only
  # applied when the build is configured -- so a patch written against the
  # library's own CMakeLists was being offered the tree it sits in.
  set(cme_patch_tree "${${port}_SOURCE_DIR}")
  if(source_subdir)
    set(cme_patch_tree "${cme_patch_tree}/${source_subdir}")
  endif()
  cme_apply_patches(${port} "${cme_patch_tree}")

  # What was actually fetched, rather than what was asked for. A tag moves,
  # a branch certainly moves, and an archive at a URL can be replaced; the
  # commit and the digest are what a build can be held to.
  # Where it came from, beside what came. A lock that says which commit and
  # not which repository is half an answer, and the other half is what
  # anything reading the lock -- a mirror, a distribution's packaging, a
  # sandboxed build that has to fetch beforehand -- needs first.
  foreach(field GIT_REPOSITORY GITHUB_REPOSITORY GITLAB_REPOSITORY URL)
    cme_port_field(where ${port} ${field})
    if(where)
      if(field STREQUAL "GITHUB_REPOSITORY")
        set(where "https://github.com/${where}.git")
      elseif(field STREQUAL "GITLAB_REPOSITORY")
        set(where "https://gitlab.com/${where}.git")
      endif()
      cme_lock_fact("${port}" "url" "${where}")
    endif()
  endforeach()
  if(listed)
    get_property(url GLOBAL PROPERTY CME_SOURCE_${port}_${port_version}_URL)
    get_property(hash GLOBAL PROPERTY CME_SOURCE_${port}_${port_version}_HASH)
    cme_lock_fact("${port}" "url" "${url}")
    cme_lock_fact("${port}" "archive" "${hash}")
  else()
    cme_port_field(url ${port} URL)
    cme_port_field(url_hash ${port} URL_HASH)
    if(url_hash)
      cme_lock_fact("${port}" "archive" "${url_hash}")
    elseif(NOT url AND GIT_EXECUTABLE)
      execute_process(
        COMMAND "${GIT_EXECUTABLE}" -C "${${port}_SOURCE_DIR}" rev-parse HEAD
        OUTPUT_VARIABLE fetched OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET RESULT_VARIABLE told)
      if(told EQUAL 0)
        cme_lock_fact("${port}" "commit" "${fetched}")
        # And kept, because a copy of this library installed somewhere has
        # to be able to say which revision it is: a version number does not
        # distinguish two builds of the same branch, and a project that pins
        # a commit is asking for exactly one of them.
        set_property(GLOBAL PROPERTY CME_BUILT_REVISION_${port} "${fetched}")
      endif()
    endif()
  endif()
  set_property(GLOBAL APPEND PROPERTY CME_LOCK_REACHED "${port}")

  # And now the library speaks for itself.
  #
  # A consumer is expected to know two things about a library nobody has
  # ported: its name, and where it is. Everything else -- what version this
  # is, what it is licensed under, what it can optionally be, what it needs
  # -- the library knows, and says here. What the consumer already said
  # stands: it chose the library, so it decides which one.
  get_property(before GLOBAL PROPERTY CME_PORT_${port}_RECIPE)
  cme_source_ports(${port} "${${port}_SOURCE_DIR}")
  get_property(after GLOBAL PROPERTY CME_PORT_${port}_RECIPE)
  # And the file it said it in, which did not exist when the port was asked
  # for: a library carries its own description inside the tree that has to be
  # fetched first, so the digest of it can only be taken here. Without this
  # the lock held the commit of a library and nothing about the file that
  # decided what the library is -- and that file changes with the library,
  # which is the one thing a lock is for. Taken whether or not it said
  # anything this time, because a file that says nothing today is a file that
  # can say something tomorrow.
  cme_lock_port_file("${port}")
  if(NOT "${before}" STREQUAL "${after}")
    # Decided again, against a description that did not exist a moment ago.
    cme_check_closed_rules(${port})
    cme_check_licence(${port} "${port}")
    # A version the consumer did not state, because a consumer that names a
    # library and where it is has not said which version this is. The library
    # has.
    cme_port_field(said_version ${port} VERSION)
    if(said_version AND NOT said_version VERSION_EQUAL "${port_version}")
      # The tree says which version it is, and it is the tree that is being
      # built. A number settled before it arrived -- a project's guess, or
      # the version of a copy installed on this machine -- was about
      # something else.
      set(port_version "${said_version}")
      set_property(GLOBAL PROPERTY CME_PORT_${port}_VERSION_INSTALLED FALSE)
      set_property(GLOBAL PROPERTY CME_PROVIDED_VERSION_${package}
                   "${port_version}")
      # Asked again now that it is the library answering rather than a guess
      # about it. Refusing here costs a fetch and is the truth; refusing
      # before the fetch would have been a guess made from somebody else's
      # build.
      if(version AND port_version VERSION_LESS version)
        message(FATAL_ERROR
          "cmake-everywhere: something asks for ${package} ${version}, and "
          "what was fetched says it is ${port_version}. Nothing here is "
          "${version}: the copy on this machine was not, and neither is the "
          "tree that was fetched.")
      endif()
    endif()
    cme_resolve_depends(${port})
    cme_enabled_features(${port} features)
    cme_port_field(options ${port} OPTIONS)
    foreach(feature IN LISTS features)
      cme_feature_field(extra ${port} ${feature} OPTIONS)
      list(APPEND options ${extra})
    endforeach()
    if(CME_OPTIONS_${port})
      list(APPEND options ${CME_OPTIONS_${port}})
    endif()
    if(features)
      list(JOIN features ", " listed_features)
      message(STATUS "cmake-everywhere: ${port} with ${listed_features}")
    endif()
    cme_store_hit(hit ${port} "${package}" "${port_version}" "${features}")
    if(hit)
      return()
    endif()
  endif()

  # Written down after the library has spoken and not before: a project that
  # says a name and a URL has not said which version this is, and the answer
  # arrives with the tree.
  cme_lock_fact("${port}" "version" "${port_version}")

  # The name the result is kept under, worked out here rather than before the
  # fetch: what a library said about itself is part of what it is, and what a
  # thing is decides where it is kept.
  cme_store_entry(entry ${port} "${port_version}")

  if(CME_FETCH_ONLY)
    message(STATUS "cmake-everywhere: fetched ${port} ${port_version}")
    cme_note_decision("${port}" "fetched" "${port_version}")
    return()
  endif()

  # Where its tree is, for what is said about it elsewhere -- a .pc
  # variable naming a directory of it (PKGCONFIG_VARIABLES, @SOURCE@).
  set_property(GLOBAL PROPERTY CME_SOURCE_DIR_${port} "${${port}_SOURCE_DIR}")

  # What the port said it reads out of another port's tree, put there before
  # anything is asked to compile it.
  cme_place_trees(${port} "${${port}_SOURCE_DIR}")

  # What a project's own build does to its checkout before it compiles it --
  # a source written by a script of its own, say -- done here by the port:
  # cme_prepare_<port>(source), the counterpart of cme_adapt_<port>, which
  # comes after. Called at every configure; what it does is to be the same
  # each time.
  if(COMMAND cme_prepare_${port})
    cmake_language(CALL cme_prepare_${port} "${${port}_SOURCE_DIR}")
  endif()

  if(machine STREQUAL "build")
    # A program this build runs rather than a library it links: its steps
    # come into this graph with the compiler they name.
    cme_build_machine_build(${port} "${${port}_SOURCE_DIR}")
  elseif(imported)
    if(imported STREQUAL "cmake")
      cme_cmake_build(${port} "${${port}_SOURCE_DIR}")
    elseif(imported STREQUAL "meson")
      cme_meson_build(${port} "${${port}_SOURCE_DIR}")
    elseif(imported STREQUAL "make")
      cme_configure_make_build(${port} "${${port}_SOURCE_DIR}")
    elseif(imported STREQUAL "cargo")
      cme_cargo_build(${port} "${${port}_SOURCE_DIR}")
    else()
      message(FATAL_ERROR
        "cmake-everywhere: ${port} says IMPORT ${imported}, and what can be "
        "imported that way is cmake, meson, make or cargo")
    endif()
  elseif(external)
    cme_store_entry(entry ${port} "${port_version}")
    if(NOT entry)
      set(entry "${CMAKE_BINARY_DIR}/_cme/${port}-installed")
    endif()
    cme_build_external(${port} "${package}" "${port_version}" "${entry}")
    set(CME_INSTALLED_${port} "${entry}" CACHE INTERNAL "" FORCE)
  elseif(configure)
    # A project with a configure script of its own cannot be asked what it
    # would build, so it is built its own way into a prefix and what comes
    # out is what the port says comes out.
    cme_store_entry(entry ${port} "${port_version}")
    if(NOT entry)
      set(entry "${CMAKE_BINARY_DIR}/_cme/${port}-installed")
    endif()
    cme_configure_build(${port} "${${port}_SOURCE_DIR}" "${entry}")
    set(CME_INSTALLED_${port} "${entry}" CACHE INTERNAL "" FORCE)
  elseif(gn_targets)
    cme_gn_build(${port} "${${port}_SOURCE_DIR}")
  elseif(source_only AND NOT overlay)
    # A port whose result is its source tree, and nothing else.
    #
    # There is no CMakeLists here to add and nothing to import: what asked
    # for this compiles it as part of its own build, which is what TREES is
    # for. The tree was fetched and checked, and the tree is the answer.
    message(STATUS
      "cmake-everywhere: ${port} ${port_version} is sources, and they are "
      "fetched")
  elseif(overlay)
    set(CME_UPSTREAM_SOURCE_DIR "${${port}_SOURCE_DIR}")
    set(CME_UPSTREAM_VERSION "${port_version}")
    foreach(option IN LISTS options)
      # OPTIONS are "NAME VALUE" pairs, the same spelling CPM uses.
      string(REGEX REPLACE "^([^ ]+) +(.*)$" "\\1" name "${option}")
      string(REGEX REPLACE "^([^ ]+) +(.*)$" "\\2" value "${option}")
      set(${name} "${value}")
    endforeach()
    get_property(port_dir GLOBAL PROPERTY CME_PORT_${port}_DIR)
    if(NOT port_dir)
      message(FATAL_ERROR
        "cmake-everywhere: the ${port} port asks for the OVERLAY ${overlay} "
        "and was declared without a directory, so there is nowhere to look "
        "for it. A port with an OVERLAY has to be a port.cmake in a "
        "directory.")
    endif()
    add_subdirectory("${port_dir}/${overlay}"
                     "${CMAKE_BINARY_DIR}/_cme/${port}")
  else()
    # The tree, added the way CPM would have added it if it had been allowed
    # to do both at once.
    #
    # EXCLUDE_FROM_ALL: "Any install rules defined in the subdirectory or
    # below will be ignored when installing the parent directory." A
    # dependency this built is part of the consumer's build, not part of what
    # the consumer installs. SYSTEM: their headers are not yours, so their
    # warnings are not yours.
    foreach(option IN LISTS options)
      string(REGEX REPLACE "^([^ ]+) +(.*)$" "\\1" name "${option}")
      string(REGEX REPLACE "^([^ ]+) +(.*)$" "\\2" value "${option}")
      set(${name} "${value}")
    endforeach()
    # What was asked of this port, where the port itself can read it.
    #
    # A feature's OPTIONS are applied just above, and that answers everything
    # a port had already declared. A library that declares its own features in
    # its own CMakeLists has not been read yet -- it is what is about to be
    # added -- so none of its options can have been applied, and a feature
    # that decides what the library builds at all would be learned too late to
    # decide it. What it can be given is what was asked for, under the name a
    # build would have used to say the same thing.
    cme_enabled_features(${port} cme_asked_of_port)
    set(CME_FEATURES_${port} "${cme_asked_of_port}")
    set(tree "${${port}_SOURCE_DIR}")
    if(source_subdir)
      set(tree "${tree}/${source_subdir}")
    endif()
    set(built "${${port}_BINARY_DIR}")
    if(NOT built)
      set(built "${CMAKE_BINARY_DIR}/_cme/${port}")
    endif()
    cme_note_name_clash(${port} "${package}")
    # Who is speaking while the tree is read.
    #
    # A library that declares itself in its own CMakeLists -- skiff says
    # cme_declare_port(NAME skiff ... GIT_TAG main) -- was heard as "the
    # project", because nothing was said about who was speaking. And the
    # project is the one voice that overrules the revision an installed
    # description gives: so skiff's "main" replaced the commit mux had
    # pinned, the check that refuses an installed copy of another revision
    # had no commit to compare, and the skiff installed on the machine was
    # taken for skiff-widgets beside the skiff just built from source.
    #
    # What a library says about itself, and about the ports it declares, is
    # the library's: it fills in what the project did not say and overrules
    # none of what it did.
    get_property(cme_outer_origin GLOBAL PROPERTY CME_PORT_ORIGIN)
    get_property(cme_outer_directory GLOBAL PROPERTY CME_PORT_DIRECTORY)
    get_property(cme_outer_file GLOBAL PROPERTY CME_PORT_FILE)
    set_property(GLOBAL PROPERTY CME_PORT_ORIGIN "the ${port} library itself")
    set_property(GLOBAL PROPERTY CME_PORT_DIRECTORY "")
    set_property(GLOBAL PROPERTY CME_PORT_FILE "")
    if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.25)
      add_subdirectory("${tree}" "${built}" EXCLUDE_FROM_ALL SYSTEM)
    else()
      add_subdirectory("${tree}" "${built}" EXCLUDE_FROM_ALL)
    endif()
    set_property(GLOBAL PROPERTY CME_PORT_ORIGIN "${cme_outer_origin}")
    set_property(GLOBAL PROPERTY CME_PORT_DIRECTORY "${cme_outer_directory}")
    set_property(GLOBAL PROPERTY CME_PORT_FILE "${cme_outer_file}")
  endif()

  # The port says what the result has to look like. Everything upstream calls
  # its targets by its own names, and this is where they get the names their
  # consumers use.
  if(COMMAND cme_adapt_${port})
    cmake_language(CALL cme_adapt_${port} "${${port}_SOURCE_DIR}"
                   "${${port}_BINARY_DIR}")
  endif()
  # Said by the core rather than by each adapter: the port names the version
  # once, and this is the same number.
  string(TOUPPER "${package}" upper)
  cme_export_variable(${package} ${package}_VERSION "${port_version}")
  cme_export_variable(${package} ${upper}_VERSION "${port_version}")
  set_property(GLOBAL PROPERTY CME_BUILT_FEATURES_${port} "${features}")
  if(entry AND NOT external)
    cme_store_write(${port} "${package}" "${entry}")
  endif()
  list(JOIN features "," listed)
  cme_note_decision("${port}" "built" "${port_version} [${listed}]")
endfunction()

# Sources another port carries, put where this one looks for them.
#
# Skia compiles fifteen files of ICU's bidirectional algorithm out of
# third_party/externals/icu -- a directory its own dependency sync fills and
# this build never runs. What fills it here is a port: the tree that port
# fetched is linked in, so those sources arrive the way every other source
# in this registry arrives, as an archive with a digest of it, and the build
# that compiles them is still this one.
#
# A link rather than a copy, for the same reason gn is linked into a tree
# that runs it from bin/gn: it is plainly the same sources, and a copy of a
# tree that is already content-addressed is a second name for bytes that
# already have one.
#
#   TREES "third_party/externals/icu=icu-sources"
#
# The port on the right is fetched because the port on the left depends on
# it. Saying TREES without saying DEPENDS is a port asking for a tree nobody
# was asked to fetch, and that stops here rather than at a missing header.
function(cme_place_trees port source)
  cme_port_field(entries ${port} TREES)
  cme_enabled_features(${port} features)
  foreach(feature IN LISTS features)
    cme_feature_field(extra ${port} ${feature} TREES)
    list(APPEND entries ${extra})
  endforeach()
  foreach(entry IN LISTS entries)
    if(NOT entry MATCHES "^([^=]+)=(.+)$")
      message(FATAL_ERROR
        "cmake-everywhere: ${port} says TREES ${entry}, and what that is "
        "written as is <path inside this tree>=<port>")
    endif()
    set(where "${CMAKE_MATCH_1}")
    set(other "${CMAKE_MATCH_2}")
    get_property(tree GLOBAL PROPERTY CME_TREE_${other})
    if(NOT tree)
      message(FATAL_ERROR
        "cmake-everywhere: ${port} expects the sources of ${other} at "
        "${where}, and nothing fetched them. A port that says TREES has to "
        "depend on what it names.")
    endif()
    set(placed "${source}/${where}")
    if(EXISTS "${placed}")
      # The same tree from a build before this one, or a different one: a
      # store entry is reused and what was linked into it last time may have
      # been another version of this port.
      get_filename_component(there "${placed}" REALPATH)
      get_filename_component(here "${tree}" REALPATH)
      if(there STREQUAL here)
        continue()
      endif()
      if(IS_SYMLINK "${placed}")
        file(REMOVE "${placed}")
      else()
        message(FATAL_ERROR
          "cmake-everywhere: ${port} expects the sources of ${other} at "
          "${where}, and there is something else there that this build did "
          "not put there.")
      endif()
    endif()
    get_filename_component(directory "${placed}" DIRECTORY)
    file(MAKE_DIRECTORY "${directory}")
    file(CREATE_LINK "${tree}" "${placed}" SYMBOLIC RESULT status)
    if(NOT status STREQUAL "0")
      message(FATAL_ERROR
        "cmake-everywhere: the sources of ${other} could not be put at "
        "${where} inside ${port}: ${status}")
    endif()
    message(STATUS
      "cmake-everywhere: ${port} reads ${other} at ${where}")
  endforeach()
endfunction()

# ---------------------------------------------------------------- provider

# What was decided and why, for a project that wants to read it rather than
# infer it from how long the build took. Call it at the end of the top-level
# CMakeLists; the same text is written to the lock file.
function(cme_report)
  get_property(touched GLOBAL PROPERTY CME_TOUCHED)
  if(NOT touched)
    return()
  endif()
  list(REMOVE_DUPLICATES touched)
  list(SORT touched)
  set(text "")
  foreach(port IN LISTS touched)
    cme_port_field(names ${port} PROVIDES)
    list(GET names 0 package)
    get_property(how GLOBAL PROPERTY CME_ANSWERED_${package})
    get_property(version GLOBAL PROPERTY CME_PROVIDED_VERSION_${package})
    if(NOT how)
      set(how "not reached")
    endif()
    cme_why(reason ${port} "")
    get_property(origin GLOBAL PROPERTY CME_PORT_${port}_ORIGIN)
    if(NOT origin)
      set(origin "nowhere")
    endif()
    string(APPEND text
      "${port} ${version} from ${how}, asked for by ${reason}, "
      "ported by ${origin}\n")
    cme_port_field(declared ${port} FEATURES)
    cme_enabled_features(${port} enabled)
    foreach(feature IN LISTS declared)
      cme_feature_field(summary ${port} ${feature} SUMMARY)
      if(feature IN_LIST enabled)
        cme_why(why ${port} ${feature})
        string(APPEND text
          "    on  ${feature} -- ${summary} (${why})\n")
      else()
        cme_feature_refused(refused ${port} ${feature})
        if(refused)
          string(APPEND text "    no  ${feature} -- refused\n")
        else()
          # A feature nobody asked for, whose library is in the build for a
          # reason of its own: something else needs it, and needing is what
          # a port's DEPENDS says while asking is what a feature says. They
          # are two true statements about one graph, and printing only "off"
          # here reads as "not here" while the library is right there.
          set(anyway "")
          cme_feature_field(depends ${port} ${feature} DEPENDS)
          foreach(spec IN LISTS depends)
            cme_split_requirement("${spec}" dep wanted wanted_features)
            if(NOT anyway AND dep IN_LIST touched)
              cme_why(who ${dep} "")
              set(anyway "${dep} is in this build, asked for by ${who}")
            endif()
          endforeach()
          if(anyway)
            string(APPEND text
              "    --  ${feature} -- not asked for, and ${anyway}\n")
          else()
            string(APPEND text "    off ${feature} -- ${summary}\n")
          endif()
        endif()
      endif()
    endforeach()
  endforeach()
  message(STATUS "cmake-everywhere:\n${text}")
  file(WRITE "${CME_LOCK_FILE}.report" "${text}")
endfunction()

# Deciding how a package is going to be answered, once.
#
# A function rather than part of the macro below, and that is the whole
# reason it exists. The macro has no scope of its own: its variables are the
# caller's. And the system search here reads somebody else's config file,
# which is free to call find_package itself -- which comes straight back into
# the provider, which is the same macro, which overwrites the variables of
# the call still in progress. That is what it did: the port being resolved
# became the empty string half way through, for whichever package expat's
# config happened to look for.
#
# Inside a function the nested call has its own scope and cannot reach this
# one.
# Libraries that are one release cut into many pieces.
#
# Boost is 158 repositories out of one tarball, ICU is three libraries that
# must agree, Qt is dozens. Taking one of them from the system and the next
# from a source tree gives a build two versions of one library, with headers
# from one and symbols from the other, and the failure turns up as a
# constructor that reads the wrong offset. There is no diagnosing that from
# the message.
#
# So a port can name a family, and the first member to be answered decides
# for the rest: from the system, or built, and at which version. A member
# that cannot be had the same way as the first is an error naming both,
# rather than a build that mixes them.
function(cme_family_answer out port)
  cme_port_field(family ${port} FAMILY)
  set(${out} "" PARENT_SCOPE)
  if(NOT family)
    return()
  endif()
  get_property(answer GLOBAL PROPERTY CME_FAMILY_${family}_ANSWER)
  set(${out} "${answer}" PARENT_SCOPE)
endfunction()

function(cme_family_settled port package how)
  cme_port_field(family ${port} FAMILY)
  if(NOT family)
    return()
  endif()
  get_property(answer GLOBAL PROPERTY CME_FAMILY_${family}_ANSWER)
  if(answer)
    return()
  endif()
  # A piece built here because it was asked for with a feature only a build
  # here has -- Boost.PFR as a module -- says nothing about where the rest of
  # its family comes from. Settling the family on it made every piece asked
  # for after it, by anyone, built here too, beside the installed Boost the
  # umbrella had already been answered with.
  if(how STREQUAL "built")
    cme_enabled_features(${port} cme_enabled)
    foreach(cme_feature IN LISTS cme_enabled)
      cme_feature_field(cme_built_here ${port} ${cme_feature} BUILT_HERE)
      if(cme_built_here)
        return()
      endif()
    endforeach()
  endif()
  get_property(chosen GLOBAL PROPERTY CME_PROVIDED_VERSION_${package})
  set_property(GLOBAL PROPERTY CME_FAMILY_${family}_ANSWER "${how}")
  set_property(GLOBAL PROPERTY CME_FAMILY_${family}_VERSION "${chosen}")
  set_property(GLOBAL PROPERTY CME_FAMILY_${family}_FIRST "${port}")
  if(how STREQUAL "system")
    set(prose "the system")
  else()
    set(prose "here, from source")
  endif()
  message(STATUS
    "cmake-everywhere: ${family} comes from ${prose} at ${chosen}, decided "
    "by ${port}; every ${family} port in this build is answered the same way")
endfunction()

# The tree another port's sources are inside.
#
# A release that is cut into many repositories is also published as one
# archive, and taking a hundred and fifty-seven repositories to build twenty
# of them is a great deal of waiting for the same bytes. A port can say that
# its sources are a directory inside another port's, and then the archive is
# fetched once and every member is a subdirectory of it.
#
# The port named here is fetched and never built: it is a download, not a
# library.
function(cme_source_from out port)
  cme_port_field(from ${port} SOURCE_FROM)
  set(${out} "" PARENT_SCOPE)
  if(NOT from)
    return()
  endif()
  get_property(root GLOBAL PROPERTY CME_FETCHED_${from})
  if(root)
    set(${out} "${root}" PARENT_SCOPE)
    return()
  endif()
  cme_port_field(names ${from} PROVIDES)
  if(NOT names)
    message(FATAL_ERROR
      "cmake-everywhere: ${port} says its sources are inside ${from}, and "
      "there is no port called that.")
  endif()
  set(arguments NAME ${from} DOWNLOAD_ONLY YES)
  foreach(field GIT_REPOSITORY GITHUB_REPOSITORY GITLAB_REPOSITORY URL
                URL_HASH GIT_TAG GIT_SHALLOW VERSION)
    cme_port_field(value ${from} ${field})
    if(value)
      list(APPEND arguments ${field} "${value}")
    endif()
  endforeach()
  CPMAddPackage(${arguments})
  set_property(GLOBAL PROPERTY CME_FETCHED_${from} "${${from}_SOURCE_DIR}")
  cme_port_field(hash ${from} URL_HASH)
  cme_lock_fact("${from}" "archive" "${hash}")
  message(STATUS
    "cmake-everywhere: ${from} is fetched once and every port inside it is a "
    "directory of ${${from}_SOURCE_DIR}")
  set(${out} "${${from}_SOURCE_DIR}" PARENT_SCOPE)
endfunction()

# A port that is a name for other ports and builds nothing itself.
function(cme_build_virtual port package)
  cme_port_field(names ${port} TARGETS)
  cme_port_field(port_version ${port} VERSION)
  cme_resolve_depends(${port})
  # A name for other ports is whatever those turned out to be. On a machine
  # that has the library installed they are the installed one, and saying the
  # version this port pins would be reporting a number nothing in the build
  # is at.
  cme_port_field(family ${port} FAMILY)
  if(family)
    get_property(settled GLOBAL PROPERTY CME_FAMILY_${family}_VERSION)
    if(settled)
      set(port_version "${settled}")
    endif()
  endif()
  cme_enabled_features(${port} features)
  set(parts "")
  foreach(feature IN LISTS features)
    cme_feature_field(depends ${port} ${feature} DEPENDS)
    foreach(spec IN LISTS depends)
      cme_split_requirement("${spec}" dep wanted wanted_features)
      cme_port_targets(theirs ${dep})
      foreach(one IN LISTS theirs)
        if(TARGET ${one})
          list(APPEND parts "${one}")
        endif()
      endforeach()
    endforeach()
  endforeach()
  foreach(name IN LISTS names)
    if(NOT TARGET ${name})
      add_library(${name} INTERFACE IMPORTED GLOBAL)
      if(parts)
        list(REMOVE_DUPLICATES parts)
        set_property(TARGET ${name} PROPERTY INTERFACE_LINK_LIBRARIES ${parts})
      endif()
    endif()
  endforeach()
  set_property(GLOBAL PROPERTY CME_PROVIDED_VERSION_${package} "${port_version}")
  # What it was answered with, which is what a later caller asking for more
  # is compared against. Without this every caller after the first is told
  # the components it asked for are not here, and told to run cmake again --
  # which would not help, because they were here the first time.
  set_property(GLOBAL PROPERTY CME_BUILT_FEATURES_${port} "${features}")

  # What the pieces are and where they came from, for the adapter: a port
  # that builds nothing has no source directory of its own, and everything a
  # consumer reads about it is made out of its parts.
  set(trees "")
  foreach(feature IN LISTS features)
    cme_feature_field(depends ${port} ${feature} DEPENDS)
    foreach(spec IN LISTS depends)
      cme_split_requirement("${spec}" dep wanted wanted_features)
      get_property(tree GLOBAL PROPERTY CME_TREE_${dep})
      if(tree)
        list(APPEND trees "${tree}")
      endif()
    endforeach()
  endforeach()
  if(trees)
    list(REMOVE_DUPLICATES trees)
  endif()
  set_property(GLOBAL PROPERTY CME_VIRTUAL_PARTS_${port} "${parts}")
  set_property(GLOBAL PROPERTY CME_VIRTUAL_TREES_${port} "${trees}")
  if(COMMAND cme_adapt_${port})
    cmake_language(CALL cme_adapt_${port} "" "")
  endif()

  # Nothing was fetched and nothing can be pinned, which is not a hole in the
  # lock: there is nothing here to move.
  set_property(GLOBAL APPEND PROPERTY CME_LOCK_REACHED "${port}")
  list(JOIN features ", " listed)
  if(NOT listed)
    set(listed "nothing")
  endif()
  cme_note_decision("${port}" "as a name for" "${listed}")
endfunction()

# The version of a package installed here, as its CMake version file says --
# <Name>ConfigVersion.cmake or <name>-config-version.cmake, in the places
# find_package looks for a config. Read alone, that file sets PACKAGE_VERSION
# and defines nothing: no target, nothing to stay behind if the copy is then
# turned down, which is what reading the config itself would leave. The
# highest, where there are several; empty where there is none.
function(cme_installed_config_version out name)
  set(${out} "" PARENT_SCOPE)
  string(TOLOWER "${name}" lower)
  set(prefixes ${CMAKE_PREFIX_PATH} ${CMAKE_SYSTEM_PREFIX_PATH})
  if(DEFINED ENV{CMAKE_PREFIX_PATH})
    file(TO_CMAKE_PATH "$ENV{CMAKE_PREFIX_PATH}" from_environment)
    list(APPEND prefixes ${from_environment})
  endif()
  if(CMAKE_SYSROOT)
    set(rooted "")
    foreach(prefix IN LISTS prefixes)
      list(APPEND rooted "${CMAKE_SYSROOT}${prefix}")
    endforeach()
    set(prefixes ${rooted})
  endif()
  set(files "")
  foreach(prefix IN LISTS prefixes)
    if(NOT prefix OR NOT IS_DIRECTORY "${prefix}")
      continue()
    endif()
    foreach(leaf "${name}ConfigVersion.cmake" "${lower}-config-version.cmake")
      file(GLOB found
        "${prefix}/lib/cmake/${name}*/${leaf}" "${prefix}/lib64/cmake/${name}*/${leaf}"
        "${prefix}/lib/*/cmake/${name}*/${leaf}" "${prefix}/share/cmake/${name}*/${leaf}"
        "${prefix}/lib/cmake/${lower}*/${leaf}" "${prefix}/lib64/cmake/${lower}*/${leaf}"
        "${prefix}/lib/*/cmake/${lower}*/${leaf}" "${prefix}/share/${lower}*/cmake/${leaf}")
      list(APPEND files ${found})
    endforeach()
  endforeach()
  set(best "")
  foreach(file IN LISTS files)
    cme_read_config_version(one "${file}")
    if(one AND (NOT best OR one VERSION_GREATER best))
      set(best "${one}")
    endif()
  endforeach()
  set(${out} "${best}" PARENT_SCOPE)
endfunction()

# One version file, read in a scope of its own: what it sets stays here.
function(cme_read_config_version out file)
  set(PACKAGE_FIND_NAME "")
  set(PACKAGE_FIND_VERSION "0")
  set(PACKAGE_FIND_VERSION_MAJOR 0)
  set(PACKAGE_FIND_VERSION_MINOR 0)
  set(PACKAGE_FIND_VERSION_PATCH 0)
  set(PACKAGE_FIND_VERSION_TWEAK 0)
  set(PACKAGE_FIND_VERSION_COUNT 1)
  set(PACKAGE_VERSION "")
  include("${file}")
  set(${out} "${PACKAGE_VERSION}" PARENT_SCOPE)
endfunction()

function(cme_resolve package port version exact features out_answer)
  # A floor learned on an earlier run, so this one does not repeat it.
  if(CME_REQUIRE_${package} AND
     (NOT version OR version VERSION_LESS CME_REQUIRE_${package}))
    set(version "${CME_REQUIRE_${package}}")
  endif()

  cme_require("${port}" "${version}" "${features}" "the project")

  # What the rest of this library was answered with, if it has a rest.
  cme_family_answer(family_answer "${port}")
  cme_port_field(family ${port} FAMILY)
  if(family_answer STREQUAL "built")
    get_property(chosen GLOBAL PROPERTY CME_FAMILY_${family}_VERSION)
    if(chosen AND NOT CME_VERSION_${port})
      set(CME_VERSION_${port} "${chosen}" CACHE STRING
          "The version of ${port}, which is the version the rest of ${family} \
is being built at" FORCE)
    endif()
  endif()

  # Read here rather than inside the branch below, because a build that
  # never looks at the system still has to know what kind of port this is.
  cme_port_field(virtual ${port} VIRTUAL)

  # A member of a family the system answered, whose targets are already
  # there -- made out of the installed umbrella's headers: that is where it
  # comes from. Built again beside them, it defines the same Boost::X a
  # second time. Not for a member asked for with a feature only a build here
  # has; that one is built.
  if(family_answer STREQUAL "system")
    cme_port_field(cme_targets ${port} TARGETS)
    set(cme_all_there TRUE)
    if(NOT cme_targets)
      set(cme_all_there FALSE)
    endif()
    foreach(cme_target IN LISTS cme_targets)
      if(NOT TARGET ${cme_target})
        set(cme_all_there FALSE)
      endif()
    endforeach()
    cme_enabled_features(${port} cme_enabled)
    foreach(cme_feature IN LISTS cme_enabled)
      cme_feature_field(cme_built_here ${port} ${cme_feature} BUILT_HERE)
      if(cme_built_here)
        set(cme_all_there FALSE)
      endif()
    endforeach()
    if(cme_all_there)
      get_property(chosen GLOBAL PROPERTY CME_FAMILY_${family}_VERSION)
      set_property(GLOBAL PROPERTY CME_PROVIDED_VERSION_${package} "${chosen}")
      cme_note_decision("${package}" "system" "${chosen}")
      set(${out_answer} "system" PARENT_SCOPE)
      return()
    endif()
  endif()

  cme_system_allowed(try_system "${package}")
  # Asked for with a feature no installed copy has: the machine is not asked
  # at all. Asking is not free -- a config that is found defines its targets
  # there and then, and a copy turned down afterwards leaves them behind, so
  # the build here meets an installed Boost::pfr already defined.
  cme_enabled_features(${port} cme_enabled_here)
  foreach(cme_feature IN LISTS cme_enabled_here)
    cme_feature_field(cme_built_here ${port} ${cme_feature} BUILT_HERE)
    if(cme_built_here)
      set(try_system FALSE)
    endif()
  endforeach()
  if(family_answer STREQUAL "built")
    # The rest of this library is being built, so this piece is too. A
    # system copy of one piece beside a built copy of another is two
    # versions of one library in one build.
    set(try_system FALSE)
  endif()
  # The same for a name for others -- Boost -- asked for with a member's
  # feature no installed copy has, that comes only from a version on
  # (Boost.PFR as a module, from 1.89), where the copy installed here is
  # older than that: the machine is not asked for the name either. Its
  # config, found, defines the members it has -- Boost's headers, its
  # context -- before the version can turn it down, and those stayed beside
  # the ones then built here: Boost::headers defined twice, an installed 1.84
  # and a built 1.92 in one build.
  #
  # Which version is installed is read from its version file, which defines
  # nothing. A copy from that version on is asked, as any is: the name is
  # the system's, and the member alone is built, at the version installed
  # (cme_system_header_members). Refusing every copy here built all of
  # Boost beside a Boost 1.90 that had everything but the one module.
  if(virtual AND try_system)
    cme_port_field(cme_family_of_it ${port} FAMILY)
    cme_port_field(cme_as_installed ${port} SYSTEM_PACKAGE)
    if(NOT cme_as_installed)
      set(cme_as_installed "${package}")
    endif()
    set(cme_installed_version "")
    if(cme_family_of_it)
      cme_installed_config_version(cme_installed_version "${cme_as_installed}")
    endif()
    if(cme_family_of_it)
      get_property(cme_all_ports GLOBAL PROPERTY CME_PORTS)
      foreach(cme_other IN LISTS cme_all_ports)
        cme_port_field(cme_other_family ${cme_other} FAMILY)
        if(NOT cme_other_family STREQUAL cme_family_of_it)
          continue()
        endif()
        get_property(cme_other_asked GLOBAL PROPERTY CME_REQUIRED_FEATURES_${cme_other})
        foreach(cme_feature IN LISTS cme_other_asked)
          cme_feature_field(cme_here ${cme_other} ${cme_feature} BUILT_HERE)
          cme_feature_field(cme_since ${cme_other} ${cme_feature} SINCE)
          if(cme_here AND cme_since AND try_system AND
             (NOT cme_installed_version OR
              cme_installed_version VERSION_LESS cme_since))
            if(cme_installed_version)
              set(cme_seen "the one installed here is ${cme_installed_version}")
            else()
              set(cme_seen "no installed ${cme_as_installed} says its version")
            endif()
            message(STATUS
              "cmake-everywhere: ${cme_other}[${cme_feature}] is asked for, "
              "which ${cme_family_of_it} has from ${cme_since} on, and "
              "${cme_seen}, so all of ${cme_family_of_it} is built here "
              "-- an installed ${package} is not asked")
            set(try_system FALSE)
          endif()
        endforeach()
      endforeach()
    endif()
  endif()
  if(try_system)
    # BYPASS_PROVIDER is what keeps this call from being routed straight back
    # here. It is the one place the keyword is allowed.
    # The name a distribution's CMake config uses, when it is not the name
    # projects write in find_package. Nothing in the registry needs it yet;
    # a port declared in a project may.
    cme_port_field(as ${port} SYSTEM_PACKAGE)
    if(NOT as)
      set(as "${package}")
    endif()
    # A port that is a name for other ports asks for those by name, because
    # that is how a machine has the library: a distribution ships Boost as
    # one package with one config that answers for every component, not as a
    # hundred and fifty-eight installable pieces. Asking without them would
    # take the headers and miss that the compiled parts are there too.
    set(asking "")
    cme_enabled_features(${port} cme_wanted_of_it)
    get_property(cme_port_dirs GLOBAL PROPERTY CME_PORT_${port}_DESCRIBED)
    get_property(cme_components GLOBAL PROPERTY CME_ASKED_COMPONENTS_${port})
    foreach(cme_feature IN LISTS cme_wanted_of_it)
      # A feature that is one of the ways a copy may be taken, rather than
      # something baked into it, is a component to whoever installed it: the
      # config an installed copy carries reads the components and hands back
      # that shape. Asked without them it hands back the one it calls its
      # default, and a copy that carries two shapes then answers "not found"
      # about the shape it has -- so the port is built from source beside a
      # perfectly good copy of it.
      cme_feature_field(cme_at_use ${port} ${cme_feature} AT_USE)
      # And the same for a name asked of a port with no file of its own.
      # Nothing here has declared it, so nothing can say it is taken at use;
      # it is what the project asked for, and the copy being asked is the one
      # it was asked of.
      if(cme_at_use OR
         (NOT cme_port_dirs AND cme_feature IN_LIST cme_components))
        list(APPEND asking "${cme_feature}")
      endif()
    endforeach()
    if(virtual)
      # Only the pieces a machine has as pieces. Boost's header-only
      # libraries are not components to a distribution -- Ubuntu ships no
      # boost_align-config.cmake and never will, because there is nothing to
      # configure -- so asking for them is asking the installed copy for
      # something it has no word for, and being told no about all of it.
      cme_enabled_features(${port} wanted)
      foreach(cme_feature IN LISTS wanted)
        cme_feature_field(separate ${port} ${cme_feature} SYSTEM_COMPONENT)
        cme_feature_field(at_use ${port} ${cme_feature} AT_USE)
        if(separate OR at_use)
          list(APPEND asking "${cme_feature}")
        endif()
      endforeach()
    endif()
    # What the machine's copy makes when it is read -- its targets, and the
    # variables it sets -- looked at on either side of reading it: a config
    # file that is not written to be read twice (HarfBuzz's makes its
    # targets again each time, with no guard) is not read a second time to
    # answer the caller. What it set is handed over instead.
    get_property(cme_targets_before DIRECTORY PROPERTY IMPORTED_TARGETS)
    get_cmake_property(cme_variables_before VARIABLES)
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM TRUE)
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR "${as}" "${package}")
    if(asking)
      find_package(${as} ${version} QUIET GLOBAL BYPASS_PROVIDER
                   COMPONENTS ${asking})
    else()
      find_package(${as} ${version} QUIET GLOBAL BYPASS_PROVIDER)
    endif()
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM FALSE)
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR "")
    get_property(cme_targets_made DIRECTORY PROPERTY IMPORTED_TARGETS)
    if(cme_targets_before)
      list(REMOVE_ITEM cme_targets_made ${cme_targets_before})
    endif()
    get_cmake_property(cme_variables_set VARIABLES)
    if(cme_variables_before)
      list(REMOVE_ITEM cme_variables_set ${cme_variables_before})
    endif()
    if(NOT ${as} STREQUAL "${package}" AND ${as}_FOUND)
      set(${package}_FOUND TRUE)
      set(${package}_VERSION "${${as}_VERSION}")
    endif()
    if(${package}_FOUND)
      cme_enabled_features(${port} needed)
      cme_system_has_features(usable "${package}" "${port}" "${needed}")
      if(usable)
        set_property(GLOBAL PROPERTY CME_PROVIDED_VERSION_${package}
                     "${${package}_VERSION}")
        # Kept for the answer (cme_provider): the targets reading it made,
        # and what it set, to hand to the caller without reading it again.
        # Only a config read in this call counts -- a Find module's
        # variables are the caller's to have from its own call.
        if(cme_targets_made AND ${as}_CONFIG)
          set_property(GLOBAL PROPERTY CME_SYSTEM_TARGETS_${package} "${cme_targets_made}")
          set(cme_handed "")
          foreach(cme_variable IN LISTS cme_variables_set)
            if(cme_variable MATCHES "^cme_|^CME_|^ARG")
              continue()
            endif()
            string(REPLACE ";" "@CME@" cme_encoded "${${cme_variable}}")
            list(APPEND cme_handed "${cme_variable}" "${cme_encoded}")
          endforeach()
          set_property(GLOBAL PROPERTY CME_SYSTEM_SET_${package} "${cme_handed}")
        endif()
        cme_alias_system_targets("${port}")
        # Settled before the members built here are asked for: one of them
        # -- Boost.PFR as a module -- is built at the version of the family
        # the system has, and until the family is settled there is no such
        # version to build it at, and it was built at the port's own: a 1.92
        # PFR beside an installed 1.90.
        cme_family_settled("${port}" "${package}" "system")
        if(virtual)
          cme_system_header_members("${port}" "${package}" "${needed}")
        endif()
        cme_check_promised("${port}" "${package}" "by the system")
        cme_note_decision("${package}" "system" "${${package}_VERSION}")
        set(${out_answer} "system" PARENT_SCOPE)
        return()
      endif()
    endif()
    cme_try_pkgconfig(by_pkgconfig "${port}" "${package}" "${version}"
                      "${exact}")
    if(by_pkgconfig)
      cme_enabled_features(${port} needed)
      cme_system_has_features(usable "${package}" "${port}" "${needed}")
      if(usable)
        cme_take_pkgconfig("${port}" "${package}")
        cme_alias_system_targets("${port}")
        cme_check_promised("${port}" "${package}" "through pkg-config")
        cme_family_settled("${port}" "${package}" "system")
        set(${out_answer} "pkg-config" PARENT_SCOPE)
        return()
      endif()
      # It answered and it will not do. What it said is dropped rather than
      # left behind: the port is about to be built, and a consumer reading
      # ${upper}_INCLUDE_DIRS would otherwise be handed the machine's
      # headers to compile against the library built here.
      cme_forget_exports("${package}")
    endif()
  endif()

  if(virtual)
    # Nothing installed answers for it, so it is what it is: a name for the
    # ports beside it, each of which is asked the same question in turn.
    cme_build_virtual("${port}" "${package}")
    set(${out_answer} "port" PARENT_SCOPE)
    return()
  endif()

  # ALWAYS is about libraries a machine could have. A port that says
  # SOURCE_ONLY is not one of those -- it is this project's own library, or
  # one published nowhere a system would carry it from -- and demanding it of
  # the system would stop every strict build over something no machine was
  # ever going to have.
  #
  # Neither is one the build was told to build: CME_SYSTEM_SKIA=OFF beside
  # CME_SYSTEM=ALWAYS is not a contradiction, it is a general rule and a
  # stated exception to it -- "everything from this distribution, except this
  # one, whose copy here is too old". Refusing that made the exception
  # impossible to state, and a rule that cannot be excepted is a rule
  # projects work around instead of using.
  cme_port_field(source_only ${port} SOURCE_ONLY)
  cme_port_field(system_rule ${port} SYSTEM)
  if(system_rule STREQUAL "NEVER")
    set(source_only TRUE)
  endif()
  string(TOUPPER "${package}" cme_asked_upper)
  set(cme_asked_for_port FALSE)
  if(DEFINED CME_SYSTEM_${cme_asked_upper} AND
     NOT CME_SYSTEM_${cme_asked_upper})
    set(cme_asked_for_port TRUE)
  endif()
  if(CME_SYSTEM STREQUAL "ALWAYS" AND NOT source_only AND
     NOT cme_asked_for_port)
    message(FATAL_ERROR
      "cmake-everywhere: CME_SYSTEM is ALWAYS and the system has no "
      "${package}")
  endif()
  # A member asked for with a feature only a build here has -- Boost.PFR as
  # a module -- beside a family the system answered: built here, and at the
  # version the system has, so that it is still one version of the family
  # in one build, with this piece compiled the way it was asked for.
  set(cme_here_feature FALSE)
  if(family_answer STREQUAL "system")
    cme_enabled_features(${port} cme_enabled)
    foreach(cme_feature IN LISTS cme_enabled)
      cme_feature_field(cme_built_here ${port} ${cme_feature} BUILT_HERE)
      if(cme_built_here)
        set(cme_here_feature TRUE)
      endif()
    endforeach()
  endif()
  if(cme_here_feature)
    get_property(first GLOBAL PROPERTY CME_FAMILY_${family}_FIRST)
    get_property(chosen GLOBAL PROPERTY CME_FAMILY_${family}_VERSION)
    foreach(cme_feature IN LISTS cme_enabled_here)
      cme_feature_field(cme_since ${port} ${cme_feature} SINCE)
      if(cme_since AND chosen AND chosen VERSION_LESS cme_since)
        message(FATAL_ERROR
          "cmake-everywhere: ${port}[${cme_feature}] is asked for, which "
          "${family} has from ${cme_since} on, and ${first} was already "
          "taken from the system at ${chosen}. Ask for ${port}[${cme_feature}] "
          "before anything else of ${family}, so that all of it is built "
          "here, or build all of it here with -DCME_SYSTEM=NEVER.")
      endif()
    endforeach()
    if(chosen)
      set(CME_VERSION_${port} "${chosen}" CACHE STRING
          "The version of ${port}: the version of the ${family} the system \
has, which the rest of ${family} is taken from" FORCE)
    endif()
    list(JOIN cme_enabled_here ", " cme_listed)
    message(STATUS
      "cmake-everywhere: ${first} was taken from the system at ${chosen}; "
      "${port} is asked for with ${cme_listed}, which no installed copy has, "
      "so it is built here at ${chosen} too")
  elseif(family_answer STREQUAL "system")
    get_property(first GLOBAL PROPERTY CME_FAMILY_${family}_FIRST)
    get_property(chosen GLOBAL PROPERTY CME_FAMILY_${family}_VERSION)
    message(FATAL_ERROR
      "cmake-everywhere: ${first} was taken from the system at ${chosen}, so "
      "the rest of ${family} has to come from there too, and this machine "
      "has no ${package} that will do. Building this one beside a system "
      "copy of the others would put two versions of ${family} in one build: "
      "headers from one and symbols from the other.\n"
      "Either install it, or build the whole of ${family} here with "
      "-DCME_SYSTEM_${package}=OFF on every one of them, or the simple way, "
      "-DCME_SYSTEM=NEVER.")
  endif()
  cme_build_port("${port}" "${package}" "${version}" "${exact}")
  cme_family_settled("${port}" "${package}" "built")
  set(${out_answer} "port" PARENT_SCOPE)
endfunction()

# What a later caller asks for, against what is already here. Neither a
# version nor a feature can be added to something already built, so the
# request is written down and the run stops: the next configure starts with
# it and resolves correctly from the beginning.
function(cme_check_late package port version features)
  get_property(built_features GLOBAL PROPERTY CME_BUILT_FEATURES_${port})
  get_property(answered GLOBAL PROPERTY CME_ANSWERED_${package})
  set(missing "")
  foreach(feature IN LISTS features)
    if(NOT feature IN_LIST built_features)
      list(APPEND missing "${feature}")
    endif()
  endforeach()
  if(missing AND answered STREQUAL "port")
    set(learned "${CME_FEATURES_${port}}")
    list(APPEND learned ${missing})
    list(REMOVE_DUPLICATES learned)
    list(JOIN missing ", " listed)
    if("${learned}" STREQUAL "${CME_FEATURES_${port}}")
      message(FATAL_ERROR
        "cmake-everywhere: ${port} is already asked for with ${listed} and "
        "was built without. Nothing else can explain that: look at the port.")
    endif()
    set(CME_FEATURES_${port} "${learned}" CACHE STRING
      "Features wanted from the ${port} port" FORCE)
    cme_note_decision("${package}" "needs feature" "${listed}")
    message(FATAL_ERROR
      "cmake-everywhere: rerun -- ${package} is already here without "
      "${listed}, and something now asks for it. Written down: run cmake "
      "again and it will be built with it, or use tools/configure, which "
      "does that for you.")
  endif()

  get_property(have GLOBAL PROPERTY CME_PROVIDED_VERSION_${package})
  if(version AND have AND have VERSION_LESS version)
    if(CME_REQUIRE_${package} AND
       NOT CME_REQUIRE_${package} VERSION_LESS version)
      message(FATAL_ERROR
        "cmake-everywhere: ${package} ${version} is already required and "
        "resolved to ${have} anyway. Nothing available satisfies it: raise "
        "the port, or ask for less.")
    endif()
    set(CME_REQUIRE_${package} "${version}" CACHE STRING
      "Lowest acceptable ${package}, learned from a later caller" FORCE)
    cme_note_decision("${package}" "requires" "${version}")
    message(FATAL_ERROR
      "cmake-everywhere: rerun -- ${package} is here as ${have} and something "
      "now asks for ${version}, which is later than anything this was told "
      "about. Written down: run cmake again and it will be resolved at "
      "${version} from the start, or use tools/configure, which does that "
      "for you.")
  endif()
endfunction()

# The provider itself, which has to be a macro: what it sets -- <Pkg>_FOUND
# and the variables a Find module would have set -- belongs to whoever called
# find_package, and a function would have to know their names to pass them
# back. So it stays small, and everything that could re-enter is in the
# functions above.
macro(cme_provider cme_method cme_package)

  # A config file the system installed resolves its own pieces by calling
  # find_package again, and those calls arrive here. They must not: a copy
  # of a library that somebody else built was built against the rest of what
  # is installed, and answering one of its pieces with something built here
  # puts two versions of one library in one build -- the same mix a family
  # exists to prevent, arriving through the back door.
  #
  # So while a system copy is being looked for, this steps aside and lets
  # CMake search the way it would without a provider.
  get_property(cme_bypassing GLOBAL PROPERTY CME_INSIDE_SYSTEM)
  # Except for a feature no copy is taken for -- built in every build that
  # asks for it (BUILT_HERE), as Boost.PFR's module is: what the system copy
  # asks of it is built here, as it was where the copy was built. No system
  # has one to answer with, and asked only the system, the copy's config
  # found none and the copy was refused, silently: every library whose
  # interface imports Boost.PFR's module, installed, was built again from
  # source by whatever needed it. For this one call the search for the copy
  # is set aside, and put back at the end.
  set(cme_here_restore FALSE)
  if(cme_bypassing AND "${cme_method}" STREQUAL "FIND_PACKAGE")
    cme_load_registry()
    get_property(cme_here_port GLOBAL PROPERTY CME_PROVIDER_${cme_package})
    if(cme_here_port)
      set(cme_here_in_components FALSE)
      foreach(cme_here_argument IN ITEMS ${ARGN})
        if("${cme_here_argument}" STREQUAL "COMPONENTS" OR
           "${cme_here_argument}" STREQUAL "OPTIONAL_COMPONENTS")
          set(cme_here_in_components TRUE)
        elseif("${cme_here_argument}" MATCHES
               "^(REQUIRED|QUIET|EXACT|CONFIG|MODULE|NO_MODULE|GLOBAL|REGISTRY_VIEW|NAMES|BYPASS_PROVIDER|AT_LEAST_ONE_OF|AT_MOST_ONE_OF|EXACTLY_ONE_OF)$")
          set(cme_here_in_components FALSE)
        elseif(cme_here_in_components)
          string(REGEX REPLACE "\\[.*$" "" cme_here_feature "${cme_here_argument}")
          cme_feature_field(cme_here_built ${cme_here_port} ${cme_here_feature} BUILT_HERE)
          if(cme_here_built)
            set(cme_here_restore TRUE)
          endif()
        endif()
      endforeach()
    endif()
    if(cme_here_restore)
      get_property(cme_here_saved_for GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR)
      set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM FALSE)
      set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR "")
      set(cme_bypassing FALSE)
    endif()
  endif()
  # Stepping aside is not the same as not looking. A package the system copy
  # asks for is answered the way the system would answer it -- no port, no
  # build, the search CMake itself does -- but it is asked here, so that what
  # the build used is written down. Left to CMake, it was found and never
  # reported: a consumer of a library taken from a prefix read that the
  # library came from the system and nothing about the library under it.
  #
  # Not for the package the system is being asked about: a find module that
  # asks for its own package again, as FindGTest does, is why this steps aside
  # at all, and asking it once more here would be the loop that was there.
  if(cme_bypassing AND "${cme_method}" STREQUAL "FIND_PACKAGE")
    get_property(cme_asked_of_system GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR)
    if(NOT "${cme_package}" IN_LIST cme_asked_of_system)
      find_package(${cme_package} ${ARGN} BYPASS_PROVIDER)
      # Once: the copy's config is read when the system is asked and again
      # when the answer is handed back, and each time it asks for this.
      if(${cme_package}_FOUND)
        get_property(cme_noted GLOBAL PROPERTY CME_DECISIONS)
        if(NOT "${cme_package} system ${${cme_package}_VERSION}" IN_LIST cme_noted)
          cme_note_decision("${cme_package}" "system" "${${cme_package}_VERSION}")
        endif()
      endif()
    endif()
  endif()
  # FindPkgConfig defines pkg_check_modules when it is included, and it is
  # included by find_package(PkgConfig) -- which comes through here. So this
  # is the moment the real one exists and can be stepped in front of; doing
  # it any earlier would be undone by the module itself a moment later.
  #
  # A branch rather than an early return: this is a macro, and a return in a
  # macro returns from whoever called it, which here is somebody else's
  # CMakeLists in the middle of its own work.
  if("${cme_method}" STREQUAL "FIND_PACKAGE"
     AND "${cme_package}" STREQUAL "PkgConfig" AND NOT cme_bypassing)
    find_package(PkgConfig ${ARGN} BYPASS_PROVIDER)
    cme_install_pkgconfig_override()
  elseif("${cme_method}" STREQUAL "FIND_PACKAGE" AND NOT cme_bypassing)
    cme_load_registry()
    get_property(cme_port GLOBAL PROPERTY CME_PROVIDER_${cme_package})
    if(cme_port)
      set(cme_wanted "")
      set(cme_exact FALSE)
      set(cme_components FALSE)
      set(cme_optional FALSE)
      set(cme_group "")
      set(cme_asked_features "")
      set(cme_wanted_features "")
      set(cme_one_of "")
      foreach(cme_argument IN ITEMS ${ARGN})
        # A word find_package does not have, read by this provider and never
        # passed on. Everything after it, until the next keyword, is a set of
        # features of which the library must have one:
        #
        #   find_package(Skia REQUIRED COMPONENTS gl
        #                AT_LEAST_ONE_OF egl x11)
        #
        # COMPONENTS says every one of these, OPTIONAL_COMPONENTS says none
        # of these is required, and neither can say what a consumer means by
        # "some way of reaching GL, and I do not care which".
        if("${cme_argument}" MATCHES
           "^(AT_LEAST_ONE_OF|AT_MOST_ONE_OF|EXACTLY_ONE_OF)$")
          if(cme_group AND cme_current_group)
            list(JOIN cme_current_group "|" cme_joined)
            list(APPEND cme_one_of "${cme_group}|${cme_joined}")
          endif()
          set(cme_components FALSE)
          set(cme_group "${cme_argument}")
          set(cme_current_group "")
        elseif("${cme_argument}" STREQUAL "COMPONENTS" OR
           "${cme_argument}" STREQUAL "OPTIONAL_COMPONENTS")
          if(cme_group AND cme_current_group)
            list(JOIN cme_current_group "|" cme_joined)
            list(APPEND cme_one_of "${cme_group}|${cme_joined}")
          endif()
          set(cme_group "")
          set(cme_components TRUE)
          # The difference between the two is what an installed copy has to
          # have. A component is a requirement; an optional one says build it
          # with this, and is not a reason to refuse a copy that was built
          # without it -- which is how a project asks for "GL through
          # whichever of EGL and GLX you have".
          if("${cme_argument}" STREQUAL "OPTIONAL_COMPONENTS")
            set(cme_optional TRUE)
          else()
            set(cme_optional FALSE)
          endif()
        elseif("${cme_argument}" MATCHES
               "^(REQUIRED|QUIET|EXACT|CONFIG|MODULE|NO_MODULE|GLOBAL|REGISTRY_VIEW|NAMES|BYPASS_PROVIDER)$")
          if(cme_group AND cme_current_group)
            list(JOIN cme_current_group "|" cme_joined)
            list(APPEND cme_one_of "${cme_group}|${cme_joined}")
          endif()
          set(cme_group "")
          set(cme_components FALSE)
          if("${cme_argument}" STREQUAL "EXACT")
            set(cme_exact TRUE)
          endif()
        elseif(cme_group)
          list(APPEND cme_current_group "${cme_argument}")
        elseif(cme_components)
          # A component may say what it wants of itself, in brackets:
          #
          #   cme_find_package(Boost REQUIRED COMPONENTS pfr[modules])
          #
          # A family is one port and its pieces are components of it, so
          # "which piece" and "built how" are two different questions and
          # COMPONENTS only has room for the first. What is in the brackets
          # are features of the port, read here and never passed on -- the
          # same as every other word this reads out of a find_package.
          set(cme_bracketed "")
          if("${cme_argument}" MATCHES "^([^][]+)\\[([^][]*)\\]$")
            set(cme_argument "${CMAKE_MATCH_1}")
            string(REPLACE "," ";" cme_bracketed "${CMAKE_MATCH_2}")
            list(REMOVE_ITEM cme_bracketed "")
          endif()
          # A third-party project asking for COMPONENTS means its own
          # components: libsndfile asks Vorbis for Enc and File, which are
          # not features of anything here. Only a name this port declares is
          # read as a feature; the rest are answered as present, because a
          # port that provides the library provides all of it.
          cme_port_field(cme_declared "${cme_port}" FEATURES)
          if("${cme_argument}" IN_LIST cme_declared)
            if(cme_optional)
              list(APPEND cme_wanted_features "${cme_argument}")
            else()
              list(APPEND cme_asked_features "${cme_argument}")
            endif()
          else()
            # Not a name this port declares -- which is two different things,
            # and which of them it is cannot be known here.
            #
            # It may be somebody's own component, as above. Or the port may be
            # a partial one -- a name and where the source comes from, which
            # is all a project has to write to use a library that is not in
            # the registry -- and the library declares its features in its own
            # CMakeLists, which is not read until after this. Then the name is
            # a feature, and answering it as somebody else's component would
            # mean a project can never ask a partial port for anything the
            # library itself declares.
            #
            # So it is not decided here. It is written down as asked of this
            # port and carried into the build, where the library reads it out
            # of CME_FEATURES_<port> before it declares anything. When the
            # library does declare a feature by that name, cme_port_feature
            # makes it a feature that was required, which is what COMPONENTS
            # means. A name no declaration ever explains stays what it is now:
            # somebody's own component, answered as present, because a port
            # that provides the library provides all of it.
            set(${cme_package}_${cme_argument}_FOUND TRUE)
            if(cme_optional)
              set_property(GLOBAL APPEND PROPERTY
                           CME_WANTED_COMPONENTS_${cme_port} "${cme_argument}")
            else()
              set_property(GLOBAL APPEND PROPERTY
                           CME_ASKED_COMPONENTS_${cme_port} "${cme_argument}")
            endif()
          endif()
          # And what the brackets said. When the name in front of them is a
          # piece of a family -- pfr of Boost, a feature of the umbrella that
          # brings one port -- they are that piece's features: pfr[modules]
          # is Boost.PFR built as a module, not all of Boost. Given to the
          # umbrella, they were handed down to every piece the build uses, and
          # a piece with an interface unit of its own (type_index, through
          # beast) was built here beside the installed Boost, with everything
          # it depends on, each defining a Boost:: target the installed Boost
          # already had.
          set(cme_member "")
          if(cme_bracketed AND "${cme_argument}" IN_LIST cme_declared)
            cme_feature_field(cme_brings "${cme_port}" "${cme_argument}" DEPENDS)
            list(LENGTH cme_brings cme_brings_count)
            if(cme_brings_count EQUAL 1)
              cme_split_requirement("${cme_brings}" cme_member cme_ignored cme_ignored_features)
              cme_port_field(cme_member_declared "${cme_member}" FEATURES)
              foreach(cme_one IN LISTS cme_bracketed)
                if(NOT cme_one IN_LIST cme_member_declared)
                  set(cme_member "")
                endif()
              endforeach()
            endif()
          endif()
          foreach(cme_one IN LISTS cme_bracketed)
            if(cme_member)
              get_property(cme_member_known GLOBAL PROPERTY
                           CME_REQUIRED_FEATURES_${cme_member})
              if(NOT cme_one IN_LIST cme_member_known)
                set_property(GLOBAL APPEND PROPERTY
                             CME_REQUIRED_FEATURES_${cme_member} "${cme_one}")
              endif()
              cme_remember_why(${cme_member} ${cme_one} "the project")
            elseif(cme_optional)
              list(APPEND cme_wanted_features "${cme_one}")
            else()
              list(APPEND cme_asked_features "${cme_one}")
            endif()
          endforeach()
        elseif("${cme_argument}" MATCHES "^[0-9]+(\\.[0-9]+)*$" AND NOT cme_wanted)
          set(cme_wanted "${cme_argument}")
        endif()
      endforeach()

      if(cme_group AND cme_current_group)
        list(JOIN cme_current_group "|" cme_joined)
        list(APPEND cme_one_of "${cme_group}|${cme_joined}")
      endif()
      foreach(cme_rule IN LISTS cme_one_of)
        get_property(cme_known GLOBAL PROPERTY CME_ASKED_RULES_${cme_port})
        if(NOT cme_rule IN_LIST cme_known)
          set_property(GLOBAL APPEND PROPERTY CME_ASKED_RULES_${cme_port}
                       "${cme_rule}")
        endif()
      endforeach()
      if(cme_wanted_features)
        set_property(GLOBAL APPEND PROPERTY CME_WANTED_FEATURES_${cme_port}
                     ${cme_wanted_features})
      endif()
      cme_say_notes("${cme_port}")
      cme_note_ask("${cme_port}")
      get_property(cme_answered GLOBAL PROPERTY CME_ANSWERED_${cme_package})
      if(NOT cme_answered)
        cme_resolve("${cme_package}" "${cme_port}" "${cme_wanted}"
                    "${cme_exact}" "${cme_asked_features}" cme_answered)
        set_property(GLOBAL PROPERTY CME_ANSWERED_${cme_package}
                     "${cme_answered}")
      else()
        cme_check_late("${cme_package}" "${cme_port}" "${cme_wanted}"
                       "${cme_asked_features}")
      endif()

      if(cme_answered STREQUAL "system")
        # Asked again for each caller rather than remembered: a Find module
        # sets its variables in the scope it is called from, and the third
        # project to ask needs them as much as the first. After the first
        # time the answer is in the cache and this costs nothing.
        #
        # And said, while it is asked, that this is the system being asked --
        # because BYPASS_PROVIDER is about this call and not about what the
        # call goes on to do. FindGTest asks find_package(GTest) again inside
        # itself, that one has no bypass, and it arrives back here: the
        # provider answers "system", asks the module, the module asks the
        # provider, for as long as the stack lasts. The way out is the flag
        # the search below this already sets, which this one did not.
        # Unless its config was read in this build already and what it made
        # is there: then what it set is handed over, and it is not read
        # again. A config that makes its targets each time it is read, with
        # no guard -- HarfBuzz's -- fails on a second read, about targets
        # that exist.
        get_property(cme_system_made GLOBAL PROPERTY CME_SYSTEM_TARGETS_${cme_package})
        set(cme_read_already FALSE)
        if(cme_system_made)
          set(cme_read_already TRUE)
          foreach(cme_one IN LISTS cme_system_made)
            if(NOT TARGET ${cme_one})
              set(cme_read_already FALSE)
            endif()
          endforeach()
        endif()
        if(cme_read_already)
          get_property(cme_handed GLOBAL PROPERTY CME_SYSTEM_SET_${cme_package})
          while(cme_handed)
            list(POP_FRONT cme_handed cme_name cme_value)
            string(REPLACE "@CME@" ";" cme_value "${cme_value}")
            set(${cme_name} "${cme_value}")
          endwhile()
          set(${cme_package}_FOUND TRUE)
        else()
          set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM TRUE)
          set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR "${cme_package}")
          find_package(${cme_package} ${cme_wanted} QUIET GLOBAL BYPASS_PROVIDER)
          set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM FALSE)
          set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR "")
        endif()
        # And when that finds nothing, because the copy on this machine was
        # not recognised by a find_package in the first place.
        #
        # A library can be on a machine without being findable that way:
        # mpg123 installs a header and a .pc file and neither a Find module
        # nor a config package, so what decided it was there was pkg-config
        # and a header. The targets were made here, from that. Answering by
        # asking find_package again then reports nothing found, about a
        # library this build had already resolved and is about to link.
        if(NOT ${cme_package}_FOUND)
          cme_port_targets(cme_promised "${cme_port}")
          set(cme_all TRUE)
          foreach(cme_one IN LISTS cme_promised)
            if(NOT TARGET ${cme_one})
              set(cme_all FALSE)
            endif()
          endforeach()
          if(cme_promised AND cme_all)
            get_property(cme_exported GLOBAL PROPERTY CME_EXPORT_${cme_package})
            while(cme_exported)
              list(POP_FRONT cme_exported cme_name cme_value)
              string(REPLACE "@CME@" ";" cme_value "${cme_value}")
              set(${cme_name} "${cme_value}")
            endwhile()
            set(${cme_package}_FOUND TRUE)
          endif()
        endif()
      else()
        get_property(cme_exported GLOBAL PROPERTY CME_EXPORT_${cme_package})
        while(cme_exported)
          list(POP_FRONT cme_exported cme_name cme_value)
          string(REPLACE "@CME@" ";" cme_value "${cme_value}")
          set(${cme_name} "${cme_value}")
        endwhile()
        set(${cme_package}_FOUND TRUE)
      endif()
    endif()
  endif()
  if(cme_here_restore)
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM TRUE)
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR "${cme_here_saved_for}")
    set(cme_here_restore FALSE)
  endif()
endmacro()

# find_package, asked of this by name rather than hooked in front of it.
#
# A provider is installed by the project() that asks for one, and CMake reads
# CMAKE_PROJECT_TOP_LEVEL_INCLUDES at the top-level project() and nowhere else.
# So a library added to somebody else's build cannot have a provider, however
# much it would like to resolve what it needs -- the variable it would set is
# read above it and never below.
#
# This is the same resolution, called by its name. The words are find_package's
# own: a version, REQUIRED, COMPONENTS, and everything else this answers to.
#
#   cme_find_package(boost_pfr REQUIRED COMPONENTS modules)
#
# Where a provider is installed it steps aside, because an ordinary
# find_package already arrives at the same place and arriving twice is how a
# build gets two of something. Where none is, and no port answers to the name,
# what is left is the search CMake would have done if none of this were here.
macro(cme_find_package cme_asked_package)
  # Asked from the config file of a copy found on the system, a plain
  # find_package would arrive at a provider that steps aside (a system copy's
  # pieces come from the system). This call is not one of those pieces: the
  # copy's author wrote cme_find_package to say that what it needs is to be
  # had through the ports -- built here if the machine has none -- so it is
  # answered with the provider stepped back in for the length of the call.
  get_property(cme_find_inside_system GLOBAL PROPERTY CME_INSIDE_SYSTEM)
  if(cme_find_inside_system)
    get_property(cme_find_inside_for GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR)
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM FALSE)
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR "")
    cme_provider(FIND_PACKAGE "${cme_asked_package}" ${ARGN})
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM TRUE)
    set_property(GLOBAL PROPERTY CME_INSIDE_SYSTEM_FOR "${cme_find_inside_for}")
    if(NOT ${cme_asked_package}_FOUND)
      find_package(${cme_asked_package} ${ARGN} BYPASS_PROVIDER)
    endif()
  elseif(CME_PROVIDER_INSTALLED)
    find_package(${cme_asked_package} ${ARGN})
  else()
    cme_provider(FIND_PACKAGE "${cme_asked_package}" ${ARGN})
    if(NOT ${cme_asked_package}_FOUND)
      find_package(${cme_asked_package} ${ARGN})
    endif()
  endif()
endmacro()

# Read as a script, this file is what it says and does nothing: a provider
# can only be registered by the project() that is asking for one, and there
# is no project in `cmake -P`. What that leaves is every function here,
# which is how test/flags.cmake asks the real thing what it makes of a set
# of flags rather than asking a copy of it.
#
# Read by a build that is not the top-level one, the same and for the same
# reason: CMake refuses the call anywhere but the provider file. Such a build
# says CME_WITHOUT_PROVIDER before including this and asks for what it needs
# with `cme_find_package`, which is every part of this except the hook.
if(NOT CMAKE_SCRIPT_MODE_FILE AND NOT CME_WITHOUT_PROVIDER)
  cmake_language(SET_DEPENDENCY_PROVIDER cme_provider
                 SUPPORTED_METHODS FIND_PACKAGE)
  set(CME_PROVIDER_INSTALLED TRUE)
endif()

cmake_policy(POP)
