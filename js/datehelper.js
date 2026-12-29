export const YEAR = 2026;

const DAY = 24 * 60 * 60 * 1000;

// 1. týden = 1. ledna až první neděle, dál pondělí–neděle (stejně jako R/nejctenejsi.R a R/wiki-kandidati.R)
// vrací [první, poslední] den týdne jako UTC půlnoc
export function getWeekRange(w) {
  const jan1 = Date.UTC(YEAR, 0, 1);
  const firstMonday = jan1 - ((new Date(jan1).getUTCDay() + 6) % 7) * DAY; // může být v prosinci předchozího roku
  const start = Math.max(firstMonday + (w - 1) * 7 * DAY, jan1);
  const end = Math.min(firstMonday + ((w - 1) * 7 + 6) * DAY, Date.UTC(YEAR, 11, 31));
  return [new Date(start), new Date(end)];
}

export function getMonthName(m) {
  switch (m) {
    case 1:
      return "ledna";
    case 2:
      return "února";
    case 3:
      return "března";
    case 4:
      return "dubna";
    case 5:
      return "května";
    case 6:
      return "června";
    case 7:
      return "července";
    case 8:
      return "srpna";
    case 9:
      return "září";
    case 10:
      return "října";
    case 11:
      return "listopadu";
    case 12:
      return "prosince";
    default:
      return m;
  }
}

export function getDayText(date) {
  return `${date.getUTCDate()}. ${getMonthName(date.getUTCMonth() + 1)}`;
}

export function getDateText(weekNumber) {
  const [start, end] = getWeekRange(Number(weekNumber));

  if (start.getUTCMonth() === end.getUTCMonth()) {
    return `${start.getUTCDate()}.–${getDayText(end)}`;
  }

  return `${getDayText(start)}–${getDayText(end)}`;
}

export default { getDateText };
