// SPDX-License-Identifier: Apache-2.0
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
    return n == 3 && kept[0] == 0 && kept[1] == 1 && kept[2] == 2 ? 0 : 1;
}
