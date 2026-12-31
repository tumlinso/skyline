// SPDX-License-Identifier: Apache-2.0
#include <skyline/front.hh>

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

namespace {

using skyline::front;
using skyline::front_unique;
using skyline::maximize;
using skyline::minimize;

void require(bool ok, const char *why) {
    if (!ok) {
        fprintf(stderr, "%s\n", why);
        exit(1);
    }
}

struct Row {
    uint64_t time;
    int64_t score;
    double cost;
};

void boundaries() {
    constexpr auto time = minimize(&Row::time);
    constexpr auto score = maximize(&Row::score);
    static_assert(front<Row>(nullptr, 0, nullptr, time, score) == 0);
    static_assert(front_unique<Row>(nullptr, 0, nullptr, score) == 0);

    const Row rows[]{
        {UINT64_MAX, INT64_MAX, 0}, {UINT64_MAX-2, INT64_MIN, 0},
        {UINT64_MAX-1, INT64_MAX-1, 1}, {UINT64_MAX-1, INT64_MAX-1, 2},
        {UINT64_MAX, INT64_MAX-1, 0}, {UINT64_MAX-1, INT64_MIN, 0}
    };
    size_t out[6];
    require(front(rows, 6, out, time, score) == 4 &&
            out[0] == 0 && out[1] == 1 && out[2] == 2 && out[3] == 3, "integer limits and ties");
    require(front_unique(rows, 6, out, time, score) == 3 &&
            out[0] == 0 && out[1] == 1 && out[2] == 2, "first equal tuple");
    const double scale = 2.5;
    auto cost = minimize([scale](const Row &r) { return r.cost*scale; });
    auto quality = maximize([](const Row &r) { return r.score; });
    require(front(rows, 6, out, quality, cost) == 1 && out[0] == 0, "projected objectives");

    Row equal[6]{};
    require(front(equal, 6, out, time, score) == 6, "all equal");
    for (size_t i = 0; i < 6; ++i) require(out[i] == i, "tie order");
    require(front_unique(equal, 6, out, time, score, cost) == 1 && out[0] == 0, "all equal unique");
}

constexpr size_t capacity = 64;

// Independently enumerate every possible dominator using direct comparisons.
template<bool HighTime, bool HighScore, bool HighCost, class... Objectives>
void check(const Row *rows, size_t n, const Objectives &...objectives) {
    constexpr size_t dimensions = sizeof...(objectives);
    size_t expected[capacity], storage[capacity+2];
    size_t *out = storage+1;
    for (int unique = 0; unique <= 1; ++unique) {
        size_t count = 0;
        for (size_t i = 0; i < n; ++i) {
            const Row &a = rows[i];
            bool keep = true;
            for (size_t j = 0; j < n; ++j) {
                const Row &b = rows[j];
                const bool no_worse = (HighTime ? b.time >= a.time : b.time <= a.time) &&
                    (dimensions < 2 || (HighScore ? b.score >= a.score : b.score <= a.score)) &&
                    (dimensions < 3 || (HighCost ? b.cost >= a.cost : b.cost <= a.cost));
                const bool tied = b.time == a.time && (dimensions < 2 || b.score == a.score) &&
                    (dimensions < 3 || b.cost == a.cost);
                if (no_worse && (!tied || (unique && j < i))) keep = false;
            }
            if (keep) expected[count++] = i;
        }
        storage[0] = out[n] = SIZE_MAX;
        const size_t got = unique ? front_unique(rows, n, out, objectives...)
                                  : front(rows, n, out, objectives...);
        require(storage[0] == SIZE_MAX && out[n] == SIZE_MAX, "output bounds");
        require(got == count, "reference count");
        for (size_t k = 0; k < count; ++k) require(out[k] == expected[k], "reference index");
    }
}

template<bool HighTime, bool HighScore, class Time, class Score>
void directions(const Row *rows, size_t n, Time time, Score score) {
    check<HighTime, HighScore, false>(rows, n, time, score);
    check<HighTime, HighScore, false>(rows, n, time, score, minimize(&Row::cost));
    check<HighTime, HighScore, true>(rows, n, time, score, maximize(&Row::cost));
}

void randomized() {
    uint32_t state = 17;
    auto next = [&] {
        state = 1664525u*state + 1013904223u;
        return state >> 16;
    };
    Row rows[capacity];
    for (size_t trial = 0; trial < 260; ++trial) {
        const size_t n = trial % (capacity+1);
        for (size_t i = 0; i < n; ++i)
            rows[i] = {UINT64_MAX-next()%7, INT64_MIN+int(next()%9), 0.25*(next()%4)};
        auto low = minimize(&Row::time);
        auto high = maximize(&Row::time);
        check<false, false, false>(rows, n, low);
        check<true, false, false>(rows, n, high);
        directions<false, false>(rows, n, low, minimize(&Row::score));
        directions<false, true>(rows, n, low, maximize(&Row::score));
        directions<true, false>(rows, n, high, minimize(&Row::score));
        directions<true, true>(rows, n, high, maximize(&Row::score));
    }
}

} // namespace

int main() {
    boundaries();
    randomized();
}
