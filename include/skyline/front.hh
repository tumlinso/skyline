// SPDX-License-Identifier: Apache-2.0
#pragma once

#include <stddef.h>

namespace skyline {
namespace detail {

template<bool Maximize, class Projection>
struct Objective {
    Projection project;

    constexpr decltype(auto) value(const auto &row) const {
        if constexpr (requires { row.*project; }) return (row.*project);
        else return project(row);
    }

    // Negative when a is preferred. Compare values in their native type.
    constexpr int operator()(const auto &a, const auto &b) const {
        const auto &x = value(a);
        const auto &y = value(b);
        if (x < y) return Maximize ? 1 : -1;
        if (y < x) return Maximize ? -1 : 1;
        return 0;
    }
};

// In-place heapsort. Only nodes below n/2 can have children.
constexpr void sort_indices(size_t *indices, size_t n, const auto &before) {
    auto sift = [&](size_t i, size_t end) {
        const size_t key = indices[i];
        while (i < end/2) {
            size_t child = 2*i+1;
            if (child+1 < end && before(indices[child], indices[child+1])) ++child;
            if (!before(key, indices[child])) break;
            indices[i] = indices[child];
            i = child;
        }
        indices[i] = key;
    };
    for (size_t i = n/2; i; --i) sift(i-1, n);
    while (n > 1) {
        const size_t last = indices[--n];
        indices[n] = indices[0];
        indices[0] = last;
        sift(0, n);
    }
}

template<bool Unique, class Row, class First, class... Rest>
constexpr size_t select(const Row *rows, size_t n, size_t *indices,
                        const First &first, const Rest &...rest) {
    size_t count = 0;
    if constexpr (sizeof...(Rest) == 0) {
        for (size_t i = 0; i < n; ++i) {
            const int order = count ? first(rows[i], rows[indices[0]]) : -1;
            if (order < 0) count = 0;
            if (order < 0 || (!Unique && order == 0)) indices[count++] = i;
        }
    } else if constexpr (sizeof...(Rest) == 1) {
        const auto &second = (rest, ...);
        for (size_t i = 0; i < n; ++i) indices[i] = i;
        sort_indices(indices, n, [&](size_t i, size_t j) {
            const int x = first(rows[i], rows[j]);
            if (x) return x < 0;
            const int y = second(rows[i], rows[j]);
            return y ? y < 0 : i < j;
        });
        // In lexicographic order only a new best second value or a copy
        // of the current best tuple can survive. Compact behind the read.
        for (size_t k = 0; k < n; ++k) {
            const size_t i = indices[k];
            const size_t best = count ? indices[count-1] : i;
            const int y = count ? second(rows[i], rows[best]) : -1;
            if (y < 0 || (!Unique && y == 0 && first(rows[i], rows[best]) == 0))
                indices[count++] = i;
        }
        sort_indices(indices, count, [](size_t i, size_t j) { return i < j; });
    } else {
        for (size_t i = 0; i < n; ++i) {
            bool keep = true;
            for (size_t j = 0; j < n; ++j) {
                if (i == j) continue;
                bool strict = false;
                auto no_worse = [&](const auto &objective) {
                    const int order = objective(rows[j], rows[i]);
                    if (order < 0) strict = true;
                    return order <= 0;
                };
                if (no_worse(first) && (no_worse(rest) && ...) && (strict || (Unique && j < i))) {
                    keep = false;
                    break;
                }
            }
            if (keep) indices[count++] = i;
        }
    }
    return count;
}

} // namespace detail

// Supply a data member pointer or a const-callable projection of a const row.
// Results must be deterministic and strictly weakly ordered by < (no NaNs).
template<class Projection>
constexpr auto minimize(Projection project) {
    return detail::Objective<false, Projection>{static_cast<Projection&&>(project)};
}

template<class Projection>
constexpr auto maximize(Projection project) {
    return detail::Objective<true, Projection>{static_cast<Projection&&>(project)};
}

// Write the nondominated row indices in input order, including ties.
// Supply n writable indices disjoint from the input. Both arrays may be
// null for n == 0. Only the returned prefix of indices is meaningful.
template<class Row, class First, class... Rest>
[[nodiscard]] constexpr size_t front(const Row *rows, size_t n, size_t *indices,
                                     const First &first, const Rest &...rest) {
    return detail::select<false>(rows, n, indices, first, rest...);
}

// Same storage contract, keeping only the first row of each tied tuple.
template<class Row, class First, class... Rest>
[[nodiscard]] constexpr size_t front_unique(const Row *rows, size_t n, size_t *indices,
                                            const First &first, const Rest &...rest) {
    return detail::select<true>(rows, n, indices, first, rest...);
}

} // namespace skyline
