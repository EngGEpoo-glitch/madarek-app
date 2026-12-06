/// A grade as "4 من 6".
///
/// A slash between two numbers is direction-neutral, so inside an Arabic
/// (right-to-left) line "4 / 6" is drawn as "6 / 4" and the grade reads wrong.
/// The word "من" carries the direction itself, so it needs no control
/// characters and reads correctly in both directions.
String scoreLabel(int score, int total) => '$score من $total';
