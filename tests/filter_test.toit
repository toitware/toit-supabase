// Copyright (C) 2026 Toit contributors.
// Use of this source code is governed by a Zero-Clause BSD license that can
// be found in the TESTS_LICENSE file.

import expect show *
import supabase.filter show *

/** Checks the encoding of filters without a Supabase server. */
main:
  a := equals "a" 1
  b := equals "b" 2
  check "a=eq.1" a
  check "a=not.eq.1" (nott a)
  check "or=(a.eq.1,b.eq.2)" (orr [a, b])
  check "not.or=(a.eq.1,b.eq.2)" (nott (orr [a, b]))
  check "not.and=(a.eq.1,b.eq.2)" (nott (andd [a, b]))
  check "and=(a.eq.1,b.eq.2)" (nott (nott (andd [a, b])))
  check "or=(a.eq.1,not.and(a.eq.1,b.eq.2))" (orr [a, nott (andd [a, b])])

check expected/string filter/Filter:
  expect-equals expected (filter.to-string --nested=false --negated=false)
