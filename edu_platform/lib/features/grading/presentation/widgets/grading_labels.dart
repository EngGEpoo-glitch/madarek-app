/// Arabic labels shared by the grading screens.
library;

/// "1 درجة واحدة", "2 درجتان", "3 درجات" ... "11 درجة".
String pointsLabel(int points) {
  if (points == 1) return 'درجة واحدة';
  if (points == 2) return 'درجتان';
  if (points <= 10) return '$points درجات';
  return '$points درجة';
}
