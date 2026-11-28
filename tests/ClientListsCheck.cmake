# The rebuilt pages must never ask the engine's own "is this an array" question of anything.
#
# A list that comes out of the client's C++ (a property, a list inside a property, a signal's
# argument) works as an array in every way, but the engine's Array.isArray answers FALSE for it
# (measured in the real app on Qt 6.9). A page that asks it throws a good answer away: Find & Add
# said "Could not search." to a search that had answered. `value instanceof Array` is true for
# the client's lists and for JavaScript's own, and is what the pages use.
#
# Run as: cmake -DROOT=<src/qml/glasshouse> -P ClientListsCheck.cmake
file(GLOB_RECURSE sources "${ROOT}/*.qml" "${ROOT}/*.js")
list(LENGTH sources count)
if(count EQUAL 0)
    message(FATAL_ERROR "No pages found under ${ROOT}.")
endif()
set(found "")
foreach(source IN LISTS sources)
    file(READ "${source}" text)
    string(FIND "${text}" "Array.isArray(" at)
    if(NOT at EQUAL -1)
        string(APPEND found "\n  ${source}")
    endif()
endforeach()
if(NOT found STREQUAL "")
    message(FATAL_ERROR "Array.isArray( is false for the client's lists; use `instanceof Array`. Found in:${found}")
endif()
message(STATUS "${count} files under ${ROOT} take the client's lists as lists.")
