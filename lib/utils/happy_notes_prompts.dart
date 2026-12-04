import 'dart:math';
import '../generated/app_localizations.dart';
import '../generated/app_localizations_en.dart';

class HappyNotesPrompts {
  HappyNotesPrompts._();
  static String getRandom(bool isPrivate, [AppLocalizations? l10n]) {
    final random = Random();
    final localizations = l10n ?? AppLocalizationsEn();
    final questions = isPrivate
        ? [
            localizations.privatePromptSmile,
            localizations.privatePromptGrateful,
            localizations.privatePromptJoy,
            localizations.privatePromptGoal,
            localizations.privatePromptLearned,
            localizations.privatePromptChallenge,
            localizations.privatePromptWitnessedKindness,
            localizations.privatePromptPerformedKindness,
            localizations.privatePromptFavoriteQuote,
            localizations.privatePromptFavoriteSaying,
            localizations.privatePromptPlace,
            localizations.privatePromptVictory,
            localizations.privatePromptLookingForward,
            localizations.privatePromptAdviceHelpful,
          ]
        : [
            localizations.publicPromptTip,
            localizations.publicPromptHack,
            localizations.publicPromptBook,
            localizations.publicPromptMovie,
            localizations.publicPromptExperience,
            localizations.publicPromptAdvice,
            localizations.publicPromptHobby,
            localizations.publicPromptActivity,
            localizations.publicPromptFact,
            localizations.publicPromptTrivia,
            localizations.publicPromptRecipe,
            localizations.publicPromptDish,
            localizations.publicPromptWonderfulPlace,
            localizations.publicPromptMotivatingQuote,
            localizations.publicPromptMotivatingQuoteShort,
            localizations.publicPromptMotivatingSaying,
            localizations.publicPromptProduct,
            localizations.publicPromptService,
          ];
    return questions[random.nextInt(questions.length)];
  }
}
