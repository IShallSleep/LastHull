import { useBackend, useLocalState } from '../backend';
import { Box, Section, Stack } from '../components';
import { Window } from '../layouts';

const CELL = 14;

// Overmap y grows northwards; the map draws north up.
const toSvg = (size, x, y) => ({
  x: (x - 1) * CELL,
  y: (size - y) * CELL,
});

// Where to draw a label next to the point (cx, cy) so it stays inside the map:
// to the right of the point, or to the left near the right edge, and never above or below the map.
const labelAt = (full, cx, cy, text, dy, fontSize) => {
  const width = text.length * fontSize * 0.6; // rough width of the text
  const flip = cx + 8 + width > full;
  let x = flip ? cx - 8 : cx + 8;
  if (flip && x - width < 0) {
    x = Math.min(full, width); // too long for either side: keep its left end in view
  }
  const y = Math.min(Math.max(cy + dy, fontSize), full - 3);
  return { x, y, anchor: flip ? 'end' : 'start' };
};

const OUTLINE = {
  'paint-order': 'stroke',
  'stroke': '#000000',
  'stroke-width': '3px',
};

const ZoneRect = (props) => {
  const { size, bounds, ...rest } = props;
  const corner = toSvg(size, bounds[0], bounds[3]);
  return (
    <rect
      x={corner.x}
      y={corner.y}
      width={(bounds[1] - bounds[0] + 1) * CELL}
      height={(bounds[3] - bounds[2] + 1) * CELL}
      {...rest}
    />
  );
};

const LegendItem = (props) => {
  const { color, label, outline } = props;
  return (
    <Stack.Item>
      <Box
        inline
        width="12px"
        height="12px"
        mr={0.5}
        style={{
          'vertical-align': 'middle',
          'background-color': outline ? 'transparent' : color,
          'border': outline ? `2px solid ${color}` : 'none',
        }}
      />
      {label}
    </Stack.Item>
  );
};

export const BattleRoyaleSectorMap = (_props, context) => {
  const { data } = useBackend(context);
  // The clicked planet or ship: { name, x, y }. Native SVG tooltips don't show in BYOND's browser.
  const [selected, setSelected] = useLocalState(context, 'selected', null);
  const isSelected = (thing) =>
    selected &&
    selected.name === thing.name &&
    selected.x === thing.x &&
    selected.y === thing.y;
  const {
    size = 0,
    zone,
    next,
    planets = [],
    ships = [],
    you,
    sweepLeft,
    status = [],
  } = data;
  const full = size * CELL;
  return (
    <Window title="Sector Map" width={full + 40} height={full + 260}>
      <Window.Content scrollable>
        <Section>
          {!size && <Box color="label">No sector map this round.</Box>}
          {!!size && (
            <svg
              width={full}
              height={full}
              viewBox={`0 0 ${full} ${full}`}
              style={{ 'background-color': '#11122b' }}
            >
              {/* The storm: everything, with the safe zone cut out on top. */}
              <rect x={0} y={0} width={full} height={full} fill="#5a1220" />
              {zone && <ZoneRect size={size} bounds={zone} fill="#11122b" />}
              {/* Squares the next zone leaves out. */}
              {zone && next && (
                <ZoneRect
                  size={size}
                  bounds={zone}
                  fill="#c9b52a"
                  fill-opacity={0.22}
                />
              )}
              {next && <ZoneRect size={size} bounds={next} fill="#11122b" />}
              {/* Grid every 5 squares. */}
              {Array.from({ length: Math.floor(size / 5) + 1 }, (_, i) => (
                <g key={i}>
                  <line
                    x1={i * 5 * CELL}
                    y1={0}
                    x2={i * 5 * CELL}
                    y2={full}
                    stroke="#2b2d55"
                  />
                  <line
                    x1={0}
                    y1={full - i * 5 * CELL}
                    x2={full}
                    y2={full - i * 5 * CELL}
                    stroke="#2b2d55"
                  />
                </g>
              ))}
              {next && (
                <ZoneRect
                  size={size}
                  bounds={next}
                  fill="none"
                  stroke="#3dff6e"
                  stroke-width={2}
                />
              )}
              {planets.map((planet) => {
                const point = toSvg(size, planet.x, planet.y);
                const cx = point.x + CELL / 2;
                const cy = point.y + CELL / 2;
                return (
                  <g
                    key={`${planet.x}-${planet.y}`}
                    style={{ cursor: 'pointer' }}
                    onClick={() => setSelected(planet)}
                  >
                    <circle cx={cx} cy={cy} r={CELL / 2} fill="transparent" />
                    <circle
                      cx={cx}
                      cy={cy}
                      r={planet.signal ? 3 : 5}
                      fill={planet.color}
                    />
                    {isSelected(planet) && (
                      <circle
                        cx={cx}
                        cy={cy}
                        r={8}
                        fill="none"
                        stroke="#ffffff"
                        stroke-dasharray="3,2"
                      />
                    )}
                  </g>
                );
              })}
              {ships.map((ship) => {
                const point = toSvg(size, ship.x, ship.y);
                const cx = point.x + CELL / 2;
                const cy = point.y + CELL / 2;
                return (
                  <g
                    key={ship.name}
                    style={{ cursor: 'pointer' }}
                    onClick={() => setSelected(ship)}
                  >
                    <circle cx={cx} cy={cy} r={CELL / 2} fill="transparent" />
                    <polygon
                      points={`${cx},${cy - 6} ${cx - 5},${cy + 5} ${cx + 5},${
                        cy + 5
                      }`}
                      fill={ship.bounty ? '#ffc93c' : '#ff4d4d'}
                    />
                    {(() => {
                      const at = labelAt(full, cx, cy, ship.name, 4, 10);
                      return (
                        <text
                          x={at.x}
                          y={at.y}
                          fill="#ff9a9a"
                          font-size="10px"
                          text-anchor={at.anchor}
                          style={OUTLINE}
                        >
                          {ship.name}
                        </text>
                      );
                    })()}
                  </g>
                );
              })}
              {you &&
                (() => {
                  const point = toSvg(size, you.x, you.y);
                  const cx = point.x + CELL / 2;
                  const cy = point.y + CELL / 2;
                  return (
                    <g>
                      <circle
                        cx={cx}
                        cy={cy}
                        r={7}
                        fill="none"
                        stroke="#ffffff"
                        stroke-width={2}
                      />
                      <circle cx={cx} cy={cy} r={2} fill="#ffffff" />
                      {(() => {
                        const label = `You (${you.x}, ${you.y})`;
                        const at = labelAt(full, cx, cy, label, -6, 10);
                        return (
                          <text
                            x={at.x}
                            y={at.y}
                            fill="#ffffff"
                            font-size="10px"
                            text-anchor={at.anchor}
                            style={OUTLINE}
                          >
                            {label}
                          </text>
                        );
                      })()}
                    </g>
                  );
                })()}
              {selected &&
                (() => {
                  const point = toSvg(size, selected.x, selected.y);
                  const label = `${selected.name} (${selected.x}, ${selected.y})`;
                  const at = labelAt(
                    full,
                    point.x + CELL / 2,
                    point.y + CELL / 2,
                    label,
                    -10,
                    11
                  );
                  return (
                    <text
                      x={at.x}
                      y={at.y}
                      fill="#ffffff"
                      font-size="11px"
                      text-anchor={at.anchor}
                      style={OUTLINE}
                    >
                      {label}
                    </text>
                  );
                })()}
            </svg>
          )}
        </Section>
        <Section>
          <Stack wrap="wrap" mb={1}>
            <LegendItem color="#5a1220" label="Storm" />
            <LegendItem color="#c9b52a" label="Lost at the next stage" />
            <LegendItem color="#3dff6e" label="Next zone" outline />
            <LegendItem color="#ffffff" label="You" outline />
            <LegendItem color="#ff4d4d" label="Ships at last sweep" />
            <LegendItem color="#ffc93c" label="Bounty target" />
            <LegendItem color="#c77dff" label="Signal" />
          </Stack>
          {ships.length > 0 && (
            <Box color="bad" mb={1}>
              Sweep positions fade in {Math.floor(sweepLeft / 60)}:
              {String(sweepLeft % 60).padStart(2, '0')}.
            </Box>
          )}
          {status.map((line, index) => (
            <Box key={index} color="label">
              {line}
            </Box>
          ))}
          <Box mt={1}>
            {selected
              ? `Selected: ${selected.name}, X ${selected.x}, Y ${selected.y}`
              : 'Click a planet or ship to see its name and coordinates.'}
          </Box>
          <Box color="label">
            North is up. The grid is drawn every 5 squares.
          </Box>
        </Section>
      </Window.Content>
    </Window>
  );
};
