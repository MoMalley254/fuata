/// Issue #162: the cells of one month in a Monday-first grid, the same
/// week start as `DateSpan.week`.
///
/// `null` cells pad the first and last rows so the list is always a
/// multiple of seven; every other cell is that day at local midnight.
/// Pure: depends only on [month]'s year and month.
List<DateTime?> monthGridCells(DateTime month) {
  final first = DateTime(month.year, month.month);
  final length = DateTime(month.year, month.month + 1, 0).day;
  final lead = first.weekday - 1; // Monday is 1, Sunday is 7.

  final cells = <DateTime?>[
    for (var i = 0; i < lead; i++) null,
    for (var d = 1; d <= length; d++) DateTime(month.year, month.month, d),
  ];
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return cells;
}