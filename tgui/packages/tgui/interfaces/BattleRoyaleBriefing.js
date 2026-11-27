import { useBackend } from '../backend';
import { Box, Section } from '../components';
import { Window } from '../layouts';

const statusColor = (line) => {
  if (line.includes('STORM')) {
    return 'bad';
  }
  if (line.includes('move!')) {
    return 'average';
  }
  return null;
};

export const BattleRoyaleBriefing = (_props, context) => {
  const { data } = useBackend(context);
  const { sections = [], status = [] } = data;
  return (
    <Window title="Battle Royale: Round Briefing" width={560} height={680}>
      <Window.Content scrollable>
        <Section title="Right now">
          {status.length === 0 && <Box color="label">No data yet.</Box>}
          {status.map((line, index) => (
            <Box
              key={index}
              color={statusColor(line)}
              bold={!!statusColor(line)}
              ml={line.startsWith('- ') ? 2 : 0}
            >
              {line}
            </Box>
          ))}
        </Section>
        {sections.map((section) => (
          <Section key={section.title} title={section.title}>
            {section.lines.map((line, index) => (
              <Box key={index} mb={0.5}>
                {line}
              </Box>
            ))}
          </Section>
        ))}
      </Window.Content>
    </Window>
  );
};
