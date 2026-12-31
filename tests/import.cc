// SPDX-License-Identifier: Apache-2.0
#include <stddef.h>
import skyline;

constexpr bool check() {
    struct Trip { int price, days; };
    const Trip trips[] = {{2, 4}, {3, 4}, {2, 4}, {3, 6}};
    size_t selected[4]{};
    const auto price = skyline::minimize(&Trip::price);
    const auto days = skyline::maximize([](Trip t) { return t.days; });
    if (skyline::front(trips, 4, selected, price, days) != 3) return false;
    return skyline::front_unique(trips, 4, selected, price, days) == 2
        && selected[0] == 0 && selected[1] == 3;
}
static_assert(check());

int main() { return check() ? 0 : 1; }
