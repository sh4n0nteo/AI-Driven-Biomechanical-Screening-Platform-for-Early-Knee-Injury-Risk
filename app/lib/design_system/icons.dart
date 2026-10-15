import 'package:flutter/widgets.dart' show IconData;
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// The app's single icon vocabulary.
///
/// Every icon is the Lucide "300" weight variant, which renders at a 1.5px
/// stroke on a 24px grid (measured against the 2px default). Components use
/// these aliases only, so the stroke weight is decided in exactly one place.
/// Constants must stay `const` so the build can tree-shake the icon font.
abstract final class AppIcons {
  // Navigation
  static const IconData home = LucideIcons.house300;
  static const IconData newScreening = LucideIcons.plus300;
  static const IconData session = LucideIcons.history300;
  static const IconData methodology = LucideIcons.bookOpen300;
  static const IconData report = LucideIcons.fileText300;
  static const IconData runtime = LucideIcons.gauge300;

  // Score states: distinct glyph shapes so state survives without colour.
  static const IconData elevated = LucideIcons.circleAlert300;
  static const IconData typical = LucideIcons.circleCheck300;
  static const IconData inconclusive = LucideIcons.arrowLeftRight300;
  static const IconData checklistOnly = LucideIcons.listChecks300;
  static const IconData insufficient = LucideIcons.circleDashed300;

  // LESS item states
  static const IconData lessFlagged = LucideIcons.circleAlert300;
  static const IconData lessNotFlagged = LucideIcons.check300;
  static const IconData lessNotMeasurable = LucideIcons.circleMinus300;

  // Attribution direction
  static const IconData raisesEstimate = LucideIcons.arrowUpRight300;
  static const IconData lowersEstimate = LucideIcons.arrowDownLeft300;

  // Trust
  static const IconData onDevice = LucideIcons.shieldCheck300;
  static const IconData demo = LucideIcons.layers300;
  static const IconData lock = LucideIcons.lock300;
  static const IconData cpu = LucideIcons.cpu300;

  // Capture
  static const IconData upload = LucideIcons.upload300;
  static const IconData video = LucideIcons.fileVideo300;
  static const IconData camera = LucideIcons.camera300;
  static const IconData cameraOff = LucideIcons.cameraOff300;
  static const IconData person = LucideIcons.personStanding300;
  static const IconData ruler = LucideIcons.ruler300;
  static const IconData footprints = LucideIcons.footprints300;

  // Player
  static const IconData play = LucideIcons.play300;
  static const IconData pause = LucideIcons.pause300;
  static const IconData stepBack = LucideIcons.stepBack300;
  static const IconData stepForward = LucideIcons.stepForward300;
  static const IconData keyboard = LucideIcons.keyboard300;

  // Generic
  static const IconData check = LucideIcons.check300;
  static const IconData close = LucideIcons.x300;
  static const IconData chevronRight = LucideIcons.chevronRight300;
  static const IconData chevronLeft = LucideIcons.chevronLeft300;
  static const IconData chevronDown = LucideIcons.chevronDown300;
  static const IconData chevronUp = LucideIcons.chevronUp300;
  static const IconData info = LucideIcons.info300;
  static const IconData help = LucideIcons.circleHelp300;
  static const IconData systemError = LucideIcons.triangleAlert300;
  static const IconData retry = LucideIcons.rotateCcw300;
  static const IconData print = LucideIcons.printer300;
  static const IconData download = LucideIcons.download300;
  static const IconData timer = LucideIcons.timer300;
  static const IconData activity = LucideIcons.activity300;
  static const IconData eye = LucideIcons.eye300;
  static const IconData sun = LucideIcons.sun300;
  static const IconData moon = LucideIcons.moon300;
  static const IconData workflow = LucideIcons.workflow300;
  static const IconData panel = LucideIcons.panelRight300;
  static const IconData menu = LucideIcons.menu300;
  static const IconData trash = LucideIcons.trash2300;
  static const IconData film = LucideIcons.film300;
}
