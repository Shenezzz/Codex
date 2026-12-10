import { cellArea, gridDisk, latLngToCell, UNITS } from "npm:h3-js@4.4.0";

export type Fix = [lat: number, lng: number, accuracy: number, time: number];

export function parseFix(value: unknown): Fix | null {
  if (
    !Array.isArray(value) || value.length !== 4 ||
    !value.every((number) =>
      typeof number === "number" && Number.isFinite(number)
    )
  ) return null;
  const [lat, lng, accuracy, time] = value;
  if (
    Math.abs(lat) > 90 || Math.abs(lng) > 180 || accuracy < 0 ||
    accuracy > 30 ||
    !Number.isSafeInteger(time)
  ) return null;
  return [lat, lng, accuracy, time];
}

export function distance(a: Fix, b: Fix): number {
  const rad = Math.PI / 180;
  const h = Math.sin((b[0] - a[0]) * rad / 2) ** 2 +
    Math.cos(a[0] * rad) * Math.cos(b[0] * rad) *
      Math.sin((b[1] - a[1]) * rad / 2) ** 2;
  return 12742000 * Math.asin(Math.sqrt(Math.min(1, h)));
}

export function starter(fix: Fix, resolution: number) {
  const center = latLngToCell(fix[0], fix[1], resolution);
  return {
    local: gridDisk(center, 10),
    starter: [center, ...gridDisk(center, 1).filter((cell) => cell !== center)],
  };
}

// Mirrors the Flutter filter for saved samples. Invalid movements never advance its anchor.
export function validateWalk(input: unknown, now: number, resolution: number) {
  if (!Array.isArray(input) || input.length === 0 || input.length > 3000) {
    return null;
  }
  let started = 0;
  let ended = 0;
  let count = 0;
  let elapsed = 0;
  let meters = 0;
  const cells = new Set<string>();
  for (const segment of input) {
    if (!Array.isArray(segment) || segment.length === 0) return null;
    let segmentStart = 0;
    let last: Fix | undefined;
    let anchor: Fix | undefined;
    for (const item of segment) {
      const fix = parseFix(item);
      if (
        !fix || ++count > 3000 || fix[3] <= ended || fix[3] > now + 5000 ||
        fix[3] < now - 7 * 86400000
      ) return null;
      started ||= fix[3];
      segmentStart ||= fix[3];
      ended = fix[3];
      if (!last || !anchor || fix[3] - last[3] > 30000) {
        last = anchor = fix;
        continue;
      }
      const step = distance(anchor, fix);
      if (step <= Math.max(3, (anchor[2] + fix[2]) / 2 * 0.65)) {
        last = fix;
        continue;
      }
      if (
        distance(last, fix) >
          6 * (fix[3] - last[3]) / 1000 + (last[2] + fix[2]) / 2
      ) continue;
      meters += step;
      cells.add(latLngToCell(fix[0], fix[1], resolution));
      last = anchor = fix;
    }
    elapsed += ended - segmentStart;
  }
  if (elapsed > 7215000 || !Number.isFinite(meters)) return null;
  return {
    started: new Date(started).toISOString(),
    ended: new Date(ended).toISOString(),
    activeMs: elapsed,
    distance: meters,
    cells: [...cells].map((cell) => ({ cell, area: cellArea(cell, UNITS.m2) })),
  };
}
