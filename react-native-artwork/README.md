# React Native artwork components

This Expo app supplies a horizontally scrolling stack of portrait artwork cards, the animated memory note card, and the child selectors used on six native screens. The front artwork card grows and straightens as the stack moves; neighboring cards remain visible behind it. The note card expands and straightens when its input gains focus. Child selectors use Reanimated for color changes, checkmark entry and exit, and sibling layout movement. SwiftUI passes the current child names, colors, and selection into React Native; selection events return through the brownfield message bridge.

From the repository root, run `scripts/build-artwork-carousel.sh` after cloning or changing this component. This requires Node.js, Xcode, and CocoaPods. The command creates a local Swift Package at `react-native-artwork/artifacts/FridgeworthyArtworkCarousel-release` and refreshes Xcode package resolution. The host Xcode project links this package. Generated native sources, dependencies, and build artifacts are ignored by Git.

If the Xcode project was already open before the local package was built, choose **File → Packages → Resolve Package Versions** in Xcode to refresh that window's package graph.

The animations are original code informed by the visual behavior of the Reactiive iMessage stack, dot-sheet, and checkbox interactions demos; no source from those demos is copied into this project.
