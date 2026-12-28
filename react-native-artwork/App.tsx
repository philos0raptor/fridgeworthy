import { Image } from 'expo-image';
import * as Brownfield from 'expo-brownfield';
import { useCallback, useEffect, useRef, useState } from 'react';
import { FlatList, Pressable, StyleSheet, Text, View } from 'react-native';
import type { CellRendererProps } from '@react-native/virtualized-lists';
import Animated, {
  Extrapolation,
  interpolate,
  useAnimatedScrollHandler,
  useAnimatedStyle,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import type { SharedValue } from 'react-native-reanimated';
import NoteCard from './NoteCard';
import ChildSelector from './ChildSelector';
import type { ChildChoice } from './ChildSelector';

type ArtworkImage = { id: string; uri: string; canManage?: 'true' | 'false' };
type AppProps = {
  mode?: 'carousel' | 'note' | 'children';
  images?: ArtworkImage[];
  allowsAddingPhoto?: boolean;
  focusedPhotoID?: string;
  initialNote?: string;
  noteSessionID?: string;
  fontStyle?: string;
  sessionID?: string;
  choices?: ChildChoice[];
  selectedID?: string;
  layout?: 'rail' | 'grid' | 'compact';
  horizontalInset?: number;
  showsAddChild?: boolean;
  disabled?: boolean;
  inkColor?: string;
};
type CarouselItem = ArtworkImage & { isAddCard?: boolean };

const ITEM_WIDTH = 120;
const AnimatedList = Animated.createAnimatedComponent(FlatList<CarouselItem>);

function Card({
  item,
  index,
  height,
  cardWidth,
  scrollOffset,
  onPress,
  onLongPress,
  onReplace,
  onDelete,
  onShowActions,
  actionsVisible,
  isCentered,
  confirming,
  onConfirmingChange,
}: {
  item: CarouselItem;
  index: number;
  height: number;
  cardWidth: number;
  scrollOffset: SharedValue<number>;
  onPress: () => void;
  onLongPress: () => void;
  onReplace: () => void;
  onDelete: () => void;
  onShowActions: () => void;
  actionsVisible: boolean;
  isCentered: boolean;
  confirming: boolean;
  onConfirmingChange: (value: boolean) => void;
}) {
  const didLongPress = useRef(false);
  const actionsProgress = useSharedValue(actionsVisible ? 1 : 0);
  const confirmProgress = useSharedValue(confirming ? 1 : 0);

  useEffect(() => {
    actionsProgress.value = withTiming(actionsVisible ? 1 : 0, { duration: 220 });
  }, [actionsVisible, actionsProgress]);
  useEffect(() => {
    confirmProgress.value = withTiming(confirming ? 1 : 0, { duration: confirming ? 240 : 180 });
  }, [confirming, confirmProgress]);

  const actionStyle = useAnimatedStyle(() => ({
    opacity: actionsProgress.value,
    transform: [{ translateY: (1 - actionsProgress.value) * 16 }],
  }));
  const deleteStyle = useAnimatedStyle(() => ({
    width: 44 + confirmProgress.value * 100,
    backgroundColor: confirming ? '#A93734' : '#8F423D',
  }));
  const animatedStyle = useAnimatedStyle(() => {
    const distance = (index * ITEM_WIDTH - scrollOffset.get()) / ITEM_WIDTH;
    const magnitude = Math.abs(distance);

    return {
      opacity: interpolate(magnitude, [0, 3, 4], [1, 1, 0], Extrapolation.CLAMP),
      transform: [
        { perspective: 900 },
        {
          translateX: -distance * (ITEM_WIDTH - cardWidth * 0.28),
        },
        {
          translateY: interpolate(magnitude, [0, 1, 2, 3], [0, 8, 14, 20], Extrapolation.CLAMP) - actionsProgress.value * 5,
        },
        { scale: interpolate(magnitude, [0, 1, 2, 3], [1, 0.86, 0.75, 0.65], Extrapolation.CLAMP) * (1 + actionsProgress.value * 0.025) },
        { rotate: `${interpolate(distance, [-3, -1, 0, 1, 3], [-15, -9, 0, 9, 15], Extrapolation.CLAMP)}deg` },
        { rotateY: `${interpolate(distance, [-2, -1, -0.5, 0, 0.5, 1, 2], [-10, -8, -20, 0, 20, 8, 10], Extrapolation.CLAMP)}deg` },
      ],
    };
  }, [actionsProgress, cardWidth, index]);

  return (
    <Animated.View style={[styles.item, { height: height / 0.88 }, animatedStyle]}>
      <View style={[styles.cardShadow, { width: cardWidth, height }]}>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={item.isAddCard ? 'Add another photo' : `Artwork photo ${index + 1}`}
          onPressIn={() => { didLongPress.current = false; }}
          onPress={() => {
            if (didLongPress.current) return;
            onPress();
          }}
          onLongPress={() => {
            didLongPress.current = true;
            onLongPress();
          }}
          delayLongPress={450}
          accessibilityActions={item.isAddCard || item.canManage === 'false' ? [] : [{ name: 'showActions', label: 'Photo options' }]}
          onAccessibilityAction={(event) => {
            if (event.nativeEvent.actionName === 'showActions') onLongPress();
          }}
          style={[styles.card, { width: cardWidth, height }]}
        >
          {item.isAddCard ? (
            <View style={[styles.addCard, { width: cardWidth, height }]}>
              <Image source={require('./assets/capture.png')} style={styles.addIcon} contentFit="contain" />
            </View>
          ) : (
            <Image
              source={{ uri: item.uri }}
              style={{ width: cardWidth, height }}
              contentFit="cover"
              cachePolicy="memory-disk"
            />
          )}
        </Pressable>
        {!item.isAddCard && item.canManage !== 'false' && isCentered && !actionsVisible && (
          <Pressable
            onPress={onShowActions}
            accessibilityRole="button"
            accessibilityLabel="Photo options"
            style={styles.moreTouch}
          >
            <View style={styles.moreCircle}>
              <Text style={styles.moreText}>•••</Text>
            </View>
          </Pressable>
        )}
        {!item.isAddCard && item.canManage !== 'false' && actionsVisible && (
          <Animated.View style={[styles.photoActions, actionStyle]}>
              <Pressable
                onPress={onReplace}
                accessibilityRole="button"
                accessibilityLabel="Replace photo"
                style={styles.replaceButton}
              >
                <Text style={styles.replaceText}>Replace</Text>
              </Pressable>
              <Animated.View style={[styles.deleteButton, deleteStyle]}>
                <Pressable
                  onPress={() => {
                    if (confirming) {
                      onDelete();
                    } else {
                      onConfirmingChange(true);
                    }
                  }}
                  accessibilityRole="button"
                  accessibilityLabel={confirming ? 'Confirm delete photo' : 'Delete photo'}
                  style={styles.deleteTouch}
                >
                  {confirming ? <Text style={styles.deleteText}>Delete</Text> : (
                    <View style={styles.trashBody}>
                      <View style={styles.trashLid} />
                      <View style={styles.trashHandle} />
                    </View>
                  )}
                </Pressable>
                {confirming && (
                  <Pressable
                    onPress={() => {
                      onConfirmingChange(false);
                    }}
                    accessibilityRole="button"
                    accessibilityLabel="Cancel deletion"
                    style={styles.cancelTouch}
                  >
                    <Text style={styles.deleteText}>×</Text>
                  </Pressable>
                )}
              </Animated.View>
          </Animated.View>
        )}
      </View>
    </Animated.View>
  );
}

function StackCell({
  children,
  index,
  style,
  onLayout,
  scrollOffset,
}: CellRendererProps<CarouselItem> & { scrollOffset: SharedValue<number> }) {
  const animatedStyle = useAnimatedStyle(() => ({
    zIndex: 100 - Math.abs(index - scrollOffset.get() / ITEM_WIDTH) * 10,
  }), [index]);

  return (
    <Animated.View onLayout={onLayout} style={[style, animatedStyle]}>
      {children}
    </Animated.View>
  );
}

function ArtworkCarousel({ images = [], allowsAddingPhoto = false, focusedPhotoID }: AppProps) {
  const focusedIndex = Math.max(0, images.findIndex((image) => image.id === focusedPhotoID));
  const [viewport, setViewport] = useState({ width: 0, height: 0 });
  const [actionsID, setActionsID] = useState<string | null>(null);
  const [confirmingID, setConfirmingID] = useState<string | null>(null);
  const [selectedIndex, setSelectedIndex] = useState(focusedIndex);
  const listRef = useRef<FlatList<CarouselItem>>(null);
  const scrollOffset = useSharedValue(focusedIndex * ITEM_WIDTH);
  const onScroll = useAnimatedScrollHandler({
    onScroll: (event) => {
      scrollOffset.set(event.contentOffset.x);
    },
  });
  const items: CarouselItem[] = allowsAddingPhoto
    ? [...images, { id: 'add-photo', uri: '', isAddCard: true }]
    : images;
  const cardHeight = viewport.height * 0.88;
  const cardWidth = Math.min(250, cardHeight * 0.8);

  const renderItem = useCallback(
    ({ item, index }: { item: CarouselItem; index: number }) => (
      <Card
        item={item}
        index={index}
        height={cardHeight}
        cardWidth={cardWidth}
        scrollOffset={scrollOffset}
        onPress={() => {
          if (actionsID) {
            setActionsID(null);
            setConfirmingID(null);
            return;
          }
          const selected = Math.round(scrollOffset.get() / ITEM_WIDTH);
          if (selected !== index) {
            listRef.current?.scrollToIndex({ index, animated: true });
          } else if (item.isAddCard) {
            Brownfield.sendMessage({ type: 'artworkCarousel:addPhoto' });
          }
        }}
        onLongPress={() => {
          if (item.isAddCard || item.canManage === 'false') return;
          const selected = Math.round(scrollOffset.get() / ITEM_WIDTH);
          if (selected === index) {
            setActionsID(item.id);
            setConfirmingID(null);
          }
        }}
        onReplace={() => {
          setActionsID(null);
          setConfirmingID(null);
          Brownfield.sendMessage({ type: 'artworkCarousel:replacePhoto', photoID: item.id });
        }}
        onDelete={() => {
          setActionsID(null);
          setConfirmingID(null);
          Brownfield.sendMessage({ type: 'artworkCarousel:deletePhoto', photoID: item.id });
        }}
        onShowActions={() => {
          setActionsID(item.id);
          setConfirmingID(null);
        }}
        actionsVisible={actionsID === item.id}
        isCentered={selectedIndex === index}
        confirming={confirmingID === item.id}
        onConfirmingChange={(value) => setConfirmingID(value ? item.id : null)}
      />
    ),
    [actionsID, confirmingID, selectedIndex, cardHeight, cardWidth, scrollOffset]
  );
  const renderCell = useCallback(
    (props: CellRendererProps<CarouselItem>) => <StackCell {...props} scrollOffset={scrollOffset} />,
    [scrollOffset]
  );

  return (
    <View
      style={styles.container}
      onLayout={(event) => {
        const { width, height } = event.nativeEvent.layout;
        setViewport((current) =>
          current.width === width && current.height === height ? current : { width, height }
        );
      }}
    >
      {viewport.width > 0 && viewport.height > 0 && (
        <AnimatedList
          ref={listRef}
          data={items}
          initialScrollIndex={focusedIndex}
          renderItem={renderItem}
          CellRendererComponent={renderCell}
          keyExtractor={(item) => item.id}
          horizontal
          decelerationRate="fast"
          snapToInterval={ITEM_WIDTH}
          disableIntervalMomentum
          showsHorizontalScrollIndicator={false}
          scrollEventThrottle={16}
          onScroll={onScroll}
          onScrollBeginDrag={() => {
            setActionsID(null);
            setConfirmingID(null);
          }}
          onMomentumScrollEnd={() => {
            setSelectedIndex(Math.round(scrollOffset.get() / ITEM_WIDTH));
          }}
          onScrollEndDrag={() => {
            setSelectedIndex(Math.round(scrollOffset.get() / ITEM_WIDTH));
          }}
          removeClippedSubviews={false}
          style={styles.transparent}
          contentContainerStyle={{
            alignItems: 'center',
            paddingHorizontal: Math.max(0, (viewport.width - ITEM_WIDTH) / 2),
          }}
          getItemLayout={(_, index) => ({ length: ITEM_WIDTH, offset: ITEM_WIDTH * index, index })}
        />
      )}
    </View>
  );
}

export default function App(props: AppProps) {
  if (props.mode === 'children') {
    return (
      <ChildSelector
        mode="children"
        sessionID={props.sessionID ?? ''}
        choices={props.choices ?? []}
        selectedID={props.selectedID ?? ''}
        layout={props.layout}
        horizontalInset={props.horizontalInset}
        showsAddChild={props.showsAddChild}
        disabled={props.disabled}
        fontStyle={props.fontStyle}
        inkColor={props.inkColor}
      />
    );
  }
  if (props.mode === 'note') {
    return (
      <NoteCard
        initialNote={props.initialNote ?? ''}
        noteSessionID={props.noteSessionID ?? ''}
        fontStyle={props.fontStyle ?? 'rounded'}
      />
    );
  }

  return <ArtworkCarousel images={props.images} allowsAddingPhoto={props.allowsAddingPhoto} focusedPhotoID={props.focusedPhotoID} />;
}

const styles = StyleSheet.create({
  container: { flex: 1, backgroundColor: 'transparent' },
  transparent: { backgroundColor: 'transparent' },
  photoActions: { position: 'absolute', bottom: 14, alignSelf: 'center', flexDirection: 'row', alignItems: 'center', gap: 8 },
  replaceButton: { height: 44, minWidth: 88, paddingHorizontal: 13, borderRadius: 22, backgroundColor: 'rgba(255,255,255,0.94)', alignItems: 'center', justifyContent: 'center' },
  replaceText: { color: '#004225', fontSize: 14, fontWeight: '600' },
  deleteButton: { height: 44, borderRadius: 22, flexDirection: 'row', overflow: 'hidden', alignItems: 'center' },
  deleteTouch: { flex: 1, height: 44, alignItems: 'center', justifyContent: 'center' },
  cancelTouch: { width: 36, height: 44, alignItems: 'center', justifyContent: 'center' },
  deleteText: { color: '#FFFFFF', fontSize: 16, fontWeight: '700' },
  moreTouch: { position: 'absolute', top: 8, right: 8, width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
  moreCircle: { width: 32, height: 32, borderRadius: 16, backgroundColor: 'rgba(0,0,0,0.46)', alignItems: 'center', justifyContent: 'center' },
  moreText: { color: '#FFFFFF', fontSize: 15, fontWeight: '700', lineHeight: 18, marginTop: -3 },
  trashBody: { width: 15, height: 15, borderWidth: 2, borderTopWidth: 0, borderColor: '#FFFFFF', borderBottomLeftRadius: 2, borderBottomRightRadius: 2 },
  trashLid: { position: 'absolute', top: -4, left: -4, width: 19, height: 2, backgroundColor: '#FFFFFF', borderRadius: 1 },
  trashHandle: { position: 'absolute', top: -7, left: 3, width: 7, height: 2, backgroundColor: '#FFFFFF', borderRadius: 1 },
  item: {
    width: ITEM_WIDTH,
    alignItems: 'center',
    justifyContent: 'center',
    overflow: 'visible',
  },
  cardShadow: {
    borderRadius: 20,
    shadowColor: '#281E12',
    shadowOpacity: 0.18,
    shadowRadius: 12,
    shadowOffset: { width: 0, height: 7 },
    elevation: 7,
  },
  card: {
    overflow: 'hidden',
    borderRadius: 20,
    backgroundColor: '#F6F1E8',
  },
  addCard: {
    alignItems: 'center',
    justifyContent: 'center',
    backgroundColor: '#C9BBE8',
  },
  addIcon: { width: 88, height: 88 },
});
