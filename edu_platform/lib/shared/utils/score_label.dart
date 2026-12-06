/// A grade as "4 / 6", kept in the order it was written.
///
/// Digits and the slash carry no direction of their own, so inside an Arabic
/// (right-to-left) paragraph "4 / 6" is drawn as "6 / 4" and a grade reads
/// wrong. The left-to-right marks pin the numbers and the slash to the order
/// they have in the string.
String scoreLabel(int score, int total) => '\u200E$score / $total\u200E';
