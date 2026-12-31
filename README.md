# skyline

Find the Pareto front of an array of C++20 records. Keep a row unless
another row does at least as well on every objective and better on one.
You supply the output indices. The [single header](include/skyline/front.hh)
leaves the rows in place and allocates no memory.

```cpp
#include <skyline/front.hh>
#include <stdio.h>

struct Route {
    const char *name;
    unsigned minutes, fare;
};

int main() {
    const Route routes[] = {
        {"tram", 25, 3}, {"taxi", 12, 18}, {"walk", 45, 0}, {"bus", 30, 4}
    };
    size_t kept[4];
    const size_t n = skyline::front(routes, 4, kept,
        skyline::minimize(&Route::minutes), skyline::minimize(&Route::fare));
    for (size_t i = 0; i < n; ++i) puts(routes[kept[i]].name);
}
```

The tram beats the bus on both time and fare. The taxi is faster than
the tram and walking is cheaper. The [example](examples/routes.cc)
prints `tram`, `taxi`, `walk` in the original order.

## Choosing objectives

Mix `minimize` and `maximize` freely. Pass a data member pointer or a
function of a const row, such as `skyline::maximize([](const Route &r) {
return r.fare == 0; })`. Each objective compares its own values with
`<`. Projections can run more than once. Keep them deterministic and
make sure the values have a strict weak ordering. Handle NaNs before
calling.

* `front` keeps all tied rows on the front. `front_unique` keeps the
  first row for each tied set of objective values.
* Supply one writable `size_t` per input row, disjoint from the input.
  Only the first `n` indices returned by the example are results. They
  are zero-based and in input order. Empty input gives an empty front.
* One objective takes a linear scan. Two take O(n log n) time using the
  index array for sorting and a sweep. With three or more objectives,
  pairwise comparison takes O(d n²) time for d objectives.

## Use

```sh
c++ -std=c++20 -Iinclude examples/routes.cc -o routes
./routes
```

With CMake 3.21 or newer, use `add_subdirectory(skyline)` or install
the package and use `find_package(skyline CONFIG REQUIRED)`. Link
`skyline::skyline` for header-only use.

```sh
cmake -S . -B build
cmake --build build
ctest --test-dir build --output-on-failure
cmake --install build --prefix "$PWD/build/site"
```

For `import skyline;`, configure with `-DSKYLINE_BUILD_MODULE=ON` and
link `skyline::module`. This requires CMake 3.28 or newer and a toolchain
with module scanning, such as Ninja with Clang 18 and clang-scan-deps.
See the [module example](tests/import.cc).

[Apache License 2.0](LICENSE).
