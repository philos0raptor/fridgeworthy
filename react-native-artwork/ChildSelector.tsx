import * as Brownfield from 'expo-brownfield';
import { useEffect, useState } from 'react';
import { Pressable, ScrollView, StyleSheet, Text, useColorScheme, View } from 'react-native';
import Animated, {
  FadeIn,
  FadeOut,
  interpolate,
  interpolateColor,
  LinearTransition,
  useAnimatedStyle,
  useReducedMotion,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';

export type ChildChoice = { id: string; name: string; color: string };
export type ChildSelectorProps = {
  mode: 'children';
  sessionID: string;
  choices: ChildChoice[];
  selectedID: string;
  layout?: 'rail' | 'grid' | 'compact';
  horizontalInset?: number;
  showsAddChild?: boolean;
  disabled?: boolean;
  fontStyle?: string;
  inkColor?: string;
};

type SelectorState = Pick<
  ChildSelectorProps,
  'choices' | 'selectedID' | 'layout' | 'horizontalInset' | 'showsAddChild' | 'disabled' | 'fontStyle' | 'inkColor'
>;

function rgba(hex: string, opacity: number) {
  const value = hex.replace('#', '');
  const red = parseInt(value.slice(0, 2), 16);
  const green = parseInt(value.slice(2, 4), 16);
  const blue = parseInt(value.slice(4, 6), 16);
  return `rgba(${red}, ${green}, ${blue}, ${opacity})`;
}

function Choice({
  choice,
  checked,
  layout,
  disabled,
  fontStyle,
  ink,
  onPress,
}: {
  choice: ChildChoice;
  checked: boolean;
  layout: NonNullable<ChildSelectorProps['layout']>;
  disabled: boolean;
  fontStyle: string;
  ink: string;
  onPress: () => void;
}) {
  const reduceMotion = useReducedMotion();
  const progress = useSharedValue(checked ? 1 : 0);
  const isAll = choice.id === 'all';
  const activeFill = isAll ? 0.82 : 0.78;
  const inactiveFill = isAll ? 0.52 : layout === 'grid' ? 0.36 : 0.48;
  const activeBorder = layout === 'compact' ? ink : '#756A91';
  const inactiveBackground = rgba(choice.color, inactiveFill);
  const activeBackground = rgba(choice.color, activeFill);
  const inactiveBorder = rgba('#FFFFFF', 0.72);
  const selectedBorder = rgba(activeBorder, layout === 'compact' ? 0.58 : 0.55);
  const inactiveInk = rgba(ink, 0.78);

  useEffect(() => {
    progress.value = withTiming(checked ? 1 : 0, { duration: reduceMotion ? 0 : 150 });
  }, [checked, progress, reduceMotion]);

  const boxStyle = useAnimatedStyle(() => ({
    backgroundColor: interpolateColor(
      progress.value,
      [0, 1],
      [inactiveBackground, activeBackground]
    ),
    borderColor: interpolateColor(
      progress.value,
      [0, 1],
      [inactiveBorder, selectedBorder]
    ),
    borderWidth: interpolate(progress.value, [0, 1], [1, 1.5]),
    paddingRight: interpolate(progress.value, [0, 1], [layout === 'grid' ? 12 : 13, layout === 'grid' ? 9 : 10]),
  }));
  const labelStyle = useAnimatedStyle(() => ({
    color: interpolateColor(progress.value, [0, 1], [inactiveInk, ink]),
  }));
  const fontFamily = fontStyle === 'handwritten' ? 'Caveat' : fontStyle === 'serif' ? 'Georgia' : undefined;

  return (
    <Animated.View
      layout={reduceMotion ? undefined : LinearTransition.springify().mass(0.8)}
      style={layout === 'grid' ? styles.gridItem : undefined}
    >
      <Pressable
        onPress={onPress}
        disabled={disabled}
        accessibilityRole="checkbox"
        accessibilityLabel={choice.name}
        accessibilityState={{ checked, disabled }}
      >
        <Animated.View
          style={[
            styles.choice,
            layout === 'grid' ? styles.gridChoice : layout === 'compact' ? styles.compactChoice : styles.railChoice,
            boxStyle,
          ]}
        >
          <Animated.Text
            numberOfLines={1}
            style={[
              styles.label,
              { fontSize: layout === 'grid' ? 14 : layout === 'compact' ? 12 : 13, fontFamily },
              labelStyle,
            ]}
          >
            {choice.name}
          </Animated.Text>
          {checked && (
            <Animated.View
              entering={reduceMotion ? undefined : FadeIn.duration(350)}
              exiting={reduceMotion ? undefined : FadeOut.duration(150)}
              style={[styles.checkCircle, { backgroundColor: ink }]}
            >
              <Text style={styles.checkMark}>✓</Text>
            </Animated.View>
          )}
        </Animated.View>
      </Pressable>
    </Animated.View>
  );
}

export default function ChildSelector(props: ChildSelectorProps) {
  const [state, setState] = useState<SelectorState>({
    choices: props.choices,
    selectedID: props.selectedID,
    layout: props.layout,
    horizontalInset: props.horizontalInset,
    showsAddChild: props.showsAddChild,
    disabled: props.disabled,
    fontStyle: props.fontStyle,
    inkColor: props.inkColor,
  });
  const dark = useColorScheme() === 'dark';
  const ink = state.inkColor ?? (dark ? '#B6D4C0' : '#004225');
  const layout = state.layout ?? 'rail';
  const choices = state.choices;

  useEffect(() => {
    const subscription = Brownfield.addMessageListener((message) => {
      if (message.type !== 'childSelection:update' || message.sessionID !== props.sessionID) return;
      setState({
        choices: message.choices,
        selectedID: message.selectedID,
        layout: message.layout,
        horizontalInset: message.horizontalInset,
        showsAddChild: message.showsAddChild,
        disabled: message.disabled,
        fontStyle: message.fontStyle,
        inkColor: message.inkColor,
      });
    });
    Brownfield.sendMessage({ type: 'childSelection:ready', sessionID: props.sessionID });
    return () => subscription.remove();
  }, [props.sessionID]);

  function select(id: string) {
    if (state.disabled) return;
    setState((current) => ({ ...current, selectedID: id }));
    Brownfield.sendMessage({ type: 'childSelection:select', sessionID: props.sessionID, childID: id });
  }

  const content = (
    <View style={layout === 'grid' ? styles.grid : styles.row}>
      {choices.map((choice) => (
        <Choice
          key={choice.id}
          choice={choice}
          checked={state.selectedID === choice.id}
          layout={layout}
          disabled={Boolean(state.disabled)}
          fontStyle={state.fontStyle ?? 'rounded'}
          ink={ink}
          onPress={() => select(choice.id)}
        />
      ))}
      {state.showsAddChild && (
        <Pressable
          onPress={() => Brownfield.sendMessage({ type: 'childSelection:add', sessionID: props.sessionID })}
          accessibilityRole="button"
          accessibilityLabel="Add a child"
          style={styles.addButton}
        >
          <Text style={[styles.addMark, { color: ink }]}>+</Text>
        </Pressable>
      )}
    </View>
  );

  return layout === 'grid' ? (
    <ScrollView style={styles.root} contentContainerStyle={styles.gridScroll} showsVerticalScrollIndicator={false}>
      {content}
    </ScrollView>
  ) : (
    <ScrollView
      style={styles.root}
      horizontal
      showsHorizontalScrollIndicator={false}
      contentContainerStyle={[styles.railScroll, { paddingHorizontal: state.horizontalInset ?? 0 }]}
    >
      {content}
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: 'transparent' },
  railScroll: { alignItems: 'center' },
  gridScroll: { paddingBottom: 2 },
  row: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  grid: { flexDirection: 'row', flexWrap: 'wrap', gap: 8, justifyContent: 'space-between' },
  gridItem: { width: '48%' },
  choice: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7, borderRadius: 32, paddingLeft: 13 },
  railChoice: { paddingVertical: 8 },
  compactChoice: { paddingVertical: 7 },
  gridChoice: { height: 42, paddingLeft: 12 },
  label: { fontWeight: '500' },
  checkCircle: { width: 17, height: 17, borderRadius: 9, alignItems: 'center', justifyContent: 'center' },
  checkMark: { color: '#FFFFFF', fontSize: 12, fontWeight: '700', lineHeight: 16 },
  addButton: { width: 36, height: 36, borderRadius: 18, backgroundColor: 'rgba(255, 255, 255, 0.78)', alignItems: 'center', justifyContent: 'center' },
  addMark: { fontSize: 23, fontWeight: '600', lineHeight: 27 },
});
