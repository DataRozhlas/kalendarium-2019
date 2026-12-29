import "./byeie"; // loučíme se s IE
import { h, render } from "preact";
import { useEffect, useRef, useState } from "preact/hooks";
/** @jsx h */
import data from "./data";
import {
  getDateText, getDayText, getWeekRange, YEAR,
} from "./datehelper";

/* global Plot */ // d3 a Observable Plot se načítají z CDN (libraries v article.md)

const DAY = 24 * 60 * 60 * 1000;
const YEAR_START = new Date(Date.UTC(YEAR, 0, 1));
const YEAR_END = new Date(Date.UTC(YEAR, 11, 31));
const MONTHS = ["leden", "únor", "březen", "duben", "květen", "červen", "červenec", "srpen", "září", "říjen", "listopad", "prosinec"];
const RED = "#d52834";
const CHART_FONT_SIZE = 13;
const ASPECT = 0.525; // poměr stran fotek z iROZHLAS (600 × 315), stejný mají graf i mrak slov
const CLOUD_COLORS = ["#e41a1c", "#377eb8", "#4daf4a"]; // barvy mraků z let 2018 a 2019
const CLOUD_FONT = "Helvetica, Arial, sans-serif";

const Title = ({ link, classname, text }) => (
  <h3 className={classname}>
    {(link === "")
      ? text
      : <a href={link}>{text}</a>}
  </h3>
);

const LinkImg = ({ classname, link, src }) => (
  <a href={link}>
    <img className={classname} src={src} alt="" />
  </a>
);

const viewsText = (views) => {
  const thousands = Math.floor(views / 1000);
  if (!thousands) return views;
  return `${thousands} ${thousands >= 2 && thousands <= 4 ? "tisíce" : "tisíc"}`;
};

const peakText = ({ date, views }) => `${getDayText(date)}: ${viewsText(views)} návštěv`;

const measureCtx = document.createElement("canvas").getContext("2d");

// popisek vrcholu nesmí přesáhnout graf: vpravo od vrcholu, když se nevejde, tak vlevo, jinak nad ním;
// v grafu užším než popisek na dva řádky
const placeLabel = (label, peakX, width, el) => {
  const css = getComputedStyle(el);
  measureCtx.font = `italic ${css.fontWeight} ${CHART_FONT_SIZE}px ${css.fontFamily}`;
  const textWidth = (s) => measureCtx.measureText(s).width + s.length * (parseFloat(css.letterSpacing) || 0) + 2;
  const labelWidth = textWidth(label);
  if (peakX + 9 + labelWidth <= width) return { text: label, textAnchor: "start", dx: 9, marginTop: 14 };
  if (peakX - 9 - labelWidth >= 0) return { text: label, textAnchor: "end", dx: -9, marginTop: 14 };

  const lines = labelWidth <= width ? [label] : label.replace(": ", ":\n").split("\n");
  const half = Math.max(...lines.map(textWidth)) / 2;
  const center = Math.min(Math.max(peakX, half), width - half);
  return {
    text: lines.join("\n"), textAnchor: "middle", lineAnchor: "bottom", dx: center - peakX, dy: -9, marginTop: 12 + lines.length * CHART_FONT_SIZE * 1.2,
  };
};

// denní návštěvnost článku za rok: šedý pruh = příslušný týden, kroužek = den s nejvyšší návštěvností
const drawWikiChart = (width, days, peak, week, el) => {
  const peakX = ((peak.date - YEAR_START) / (+YEAR_END + DAY - YEAR_START)) * width;
  const { text, marginTop, ...labelPosition } = placeLabel(peakText(peak), peakX, width, el);
  const months = width < 500 ? [0, 3, 6, 9] : [0, 2, 4, 6, 8, 10];
  const [start, end] = getWeekRange(week);

  return Plot.plot({
    width,
    height: Math.round(width * ASPECT),
    marginTop,
    marginBottom: 24,
    marginLeft: 0,
    marginRight: 0,
    style: { fontSize: `${CHART_FONT_SIZE}px`, fontFamily: "inherit", overflow: "visible" },
    x: { type: "utc", domain: [YEAR_START, new Date(+YEAR_END + DAY)], axis: null },
    y: { domain: [0, peak.views], axis: null },
    marks: [
      Plot.rect([{ x1: start, x2: new Date(+end + DAY) }], {
        x1: "x1", x2: "x2", fill: "#000", fillOpacity: 0.08,
      }),
      Plot.ruleY([0], { stroke: "#999" }),
      Plot.axisX({
        ticks: months.map((m) => new Date(Date.UTC(YEAR, m, 1))),
        tickFormat: (d) => MONTHS[d.getUTCMonth()],
        textAnchor: "start",
        dx: 2,
        tickSize: 4,
        label: null,
      }),
      Plot.lineY(days, {
        x: "date", y: "views", stroke: RED, strokeWidth: 1.5,
      }),
      Plot.dot([peak], {
        x: "date", y: "views", r: 5, stroke: RED, strokeWidth: 1.5, fill: "white",
      }),
      Plot.text([peak], {
        x: "date",
        y: "views",
        text: () => text,
        ...labelPosition,
        fontStyle: "italic",
      }),
    ],
  });
};

const WikiChart = ({ views, week }) => {
  const ref = useRef(null);

  useEffect(() => {
    const el = ref.current;
    const days = views.map((v, i) => ({ date: new Date(+YEAR_START + i * DAY), views: v }));
    const peak = days.reduce((a, b) => (b.views > a.views ? b : a));
    let drawnWidth = 0;
    const draw = () => {
      if (el.clientWidth === drawnWidth) return;
      drawnWidth = el.clientWidth;
      el.replaceChildren(drawWikiChart(drawnWidth, days, peak, week, el));
    };
    draw();
    // písmo webu se může načíst až po prvním vykreslení a mít jinou šířku
    if (document.fonts.status !== "loaded") document.fonts.ready.then(() => { drawnWidth = 0; draw(); });
    const observer = new ResizeObserver(draw);
    observer.observe(el);
    return () => observer.disconnect();
  }, [views, week]);

  return <div className="wikichart" ref={ref} />;
};

const WikiDiv = ({ week }) => (
  <div className="wikidiv" id={`wiki${week[0]}`}>
    <div className="wikiheader">
      <h5 className="wikilead">Nejčtenější na Wikipedii</h5>
      <Title
        link={`https://cs.wikipedia.org/wiki/${week[1].wiki.title.replace(/ /g, "_")}`}
        classname="wikititle"
        text={week[1].wiki.title}
      />
    </div>
    <WikiChart views={week[1].wiki.views} week={Number(week[0].replace("week", ""))} />
  </div>
);

const hash = (s) => [...s].reduce((a, c) => (a * 31 + c.charCodeAt(0)) % 1000003, 7);

// rozmístí slova po spirále od středu tak, aby se jejich obdélníky nepřekrývaly a nepřesahovaly okraj;
// vrátí null, pokud se všechna nevejdou
const placeWords = (words, width, height) => {
  const placed = [];
  const fits = (b) => b.x0 >= -width / 2 && b.x1 <= width / 2 && b.y0 >= -height / 2 && b.y1 <= height / 2
    && placed.every((p) => b.x1 <= p.x0 || b.x0 >= p.x1 || b.y1 <= p.y0 || b.y0 >= p.y1);
  for (const w of words) {
    measureCtx.font = `${w.size}px ${CLOUD_FONT}`;
    const halfW = measureCtx.measureText(w.lemma).width / 2 + 2;
    const halfH = w.size * 0.55;
    let box = null;
    for (let t = 0; t < 4000 && !box; t += 1) {
      const angle = t * 0.1; // Archimédova spirála, krok po ~0,15 px poloměru
      const r = angle * 1.5;
      const x = r * Math.cos(angle) * (width / height); // protažená do šířky jako plocha mraku
      const y = r * Math.sin(angle);
      const b = {
        ...w, x, y, x0: x - halfW, x1: x + halfW, y0: y - halfH, y1: y + halfH,
      };
      if (fits(b)) box = b;
    }
    if (!box) return null;
    placed.push(box);
  }
  return placed;
};

// rozmístění jako wordcloud v R: vodorovně, největší slova uprostřed; co se nevejde, zmenší písmo všech
const layoutCloud = (seznam, width, height) => {
  const sorted = [...seznam].sort((a, b) => b.score - a.score);
  let scale = 0.075 * width;
  for (let attempt = 0; attempt < 8; attempt += 1) {
    const placed = placeWords(sorted.map((w) => ({ ...w, size: Math.round(13 + w.score * scale) })), width, height);
    if (placed) return placed;
    scale *= 0.85;
  }
  return placeWords(sorted.map((w) => ({ ...w, size: 11 })), width, height) || [];
};

const articleUrl = (path) => `https://www.irozhlas.cz${path}`;

const WordCloud = ({ slova }) => {
  const ref = useRef(null);
  const [layout, setLayout] = useState(null);

  useEffect(() => {
    const el = ref.current;
    let drawnWidth = 0;
    const draw = () => {
      if (!el.clientWidth || el.clientWidth === drawnWidth) return;
      drawnWidth = el.clientWidth;
      const height = Math.round(drawnWidth * ASPECT);
      setLayout({ width: drawnWidth, height, words: layoutCloud(slova.seznam, drawnWidth, height) });
    };
    draw();
    const observer = new ResizeObserver(draw);
    observer.observe(el);
    return () => observer.disconnect();
  }, [slova]);

  return (
    <div className="slovacloud" ref={ref}>
      {layout && (
        <svg width={layout.width} height={layout.height}>
          <g transform={`translate(${layout.width / 2},${layout.height / 2})`}>
            {layout.words.map((d) => (
              <a href={articleUrl(slova.clanky[d.clanek].path)}>
                <title>{slova.clanky[d.clanek].title}</title>
                <text
                  className="slovo"
                  x={d.x}
                  y={d.y}
                  // Preact nepřevádí textAnchor na atribut text-anchor, proto přes style
                  style={{
                    fontSize: `${d.size}px`,
                    fontFamily: CLOUD_FONT,
                    fill: CLOUD_COLORS[hash(d.lemma) % 3],
                    textAnchor: "middle",
                    dominantBaseline: "central",
                  }}
                >
                  {d.lemma}
                </text>
              </a>
            ))}
          </g>
        </svg>
      )}
    </div>
  );
};

const SlovaDiv = ({ week }) => {
  const { slova } = week[1];
  const top = slova.seznam.reduce((a, b) => (b.score > a.score ? b : a), slova.seznam[0]);
  return (
    <div className="slovadiv" id={`slova${week[0]}`}>
      <div className="slovaheader">
        <h5 className="slovalead">O čem se psalo</h5>
        {top && <Title link={articleUrl(slova.clanky[top.clanek].path)} classname="slovatitle" text={top.lemma} />}
      </div>
      <WordCloud slova={slova} />
    </div>
  );
};

const IrDiv = ({ week }) => (
  <div className="irdiv" id={`ir${week[0]}`}>
    <div className="irheader">
      <h5 className="irlead">Nejčtenější na iROZHLAS.cz</h5>
      <Title
        link={week[1].ir.url}
        classname="irtitle"
        text={week[1].ir.title}
      />
    </div>
    <LinkImg
      link={week[1].ir.url}
      classname="irimg"
      src={week[1].ir.img}
    />
  </div>
);

const WeekTitle = ({ week }) => {
  const weekNumber = week[0].replace("week", "");
  return (
    <h2 className="weektitle">
      {`${weekNumber}. týden (${getDateText(weekNumber)})`}
    </h2>
  );
};

const WeekText = ({ text }) => (
  // eslint-disable-next-line react/no-danger
  <div className="weektext" dangerouslySetInnerHTML={{ __html: text }} />
);

const WeekDiv = ({ week }) => (
  <div className="weekdiv" id={week[0]}>
    <SlovaDiv week={week} />
    <IrDiv week={week} />
    <WikiDiv week={week} />
  </div>
);

const Calendar = () => (
  <div>
    {Object.entries(data).map(week => (
      <div>
        <div className="separator" id={`sep${week[0]}`}>• • •</div>
        <WeekTitle week={week} />
        <WeekText text={week[1].text} />
        <WeekDiv week={week} />
      </div>
    ))}
  </div>
);

// ========================================

render(<Calendar />, document.getElementById("kalendarium"));
