import { latLngToCell } from "npm:h3-js@4.4.0";
import { type Fix, starter, validateWalk } from "./validation.ts";

const now = Date.UTC(2026, 11, 10);
const fix = (
  lat: number,
  offset: number,
  lng = 76.2999,
): Fix => [lat, lng, 4, now + offset];
function check(value: unknown, message: string): asserts value {
  if (!value) throw new Error(message);
}

Deno.test("H3 uses latitude then longitude and the versioned locality is bounded", () => {
  const point = fix(9.9815, -2000);
  const cell = latLngToCell(point[0], point[1], 11);
  const area = starter(point, 11);
  check(
    area.starter.includes(cell) && area.starter.length === 7,
    "starter ring",
  );
  check(area.local.includes(cell) && area.local.length === 331, "fixed region");
});

Deno.test("accepted movement indexes boundary crossings and deduplicates a return visit", () => {
  const points = [
    fix(9.9815, -90000),
    fix(9.98165, -85000),
    fix(9.9819, -80000),
    fix(9.98165, -75000),
  ];
  const expected = new Set(
    points.slice(1).map(([lat, lng]) => latLngToCell(lat, lng, 11)),
  );
  check(expected.size === 2, "fixture needs two cells");
  const walk = validateWalk([points], now, 11);
  check(walk?.cells.length === expected.size, "unique cells");
  check(
    walk.cells.every(({ cell, area }) => expected.has(cell) && area > 0),
    "cell areas",
  );
});

Deno.test("stationary jitter, impossible jumps, GPS gaps and pause anchors award no cells", () => {
  const walk = validateWalk(
    [[
      fix(9.9815, -90000),
      fix(9.981502, -88000),
      fix(10.1, -87000),
      fix(10.2, -30000),
    ], [fix(10.3, -25000)]],
    now,
    11,
  );
  check(
    walk?.distance === 0 && walk.cells.length === 0,
    "invalid movement awarded progress",
  );
  check(walk.activeMs === 60000, "paused time was counted as active");
});

Deno.test("invalid coordinates, non-monotonic times and future times reject submission", () => {
  for (
    const segment of [[fix(999, -5000)], [fix(9, -1), fix(9.001, -1)], [
      fix(9, 6000),
    ]]
  ) {
    check(validateWalk([segment], now, 11) === null, "invalid walk accepted");
  }
});
