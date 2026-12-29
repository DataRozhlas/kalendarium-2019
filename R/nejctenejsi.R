## nejčtenější článek iROZHLAS.cz za každý týden
## vstup: CSV exporty GA4 (Reports → Engagement → Pages and screens, řazeno podle Views sestupně) v data/ga-pages/:
##   - po měsících s vedlejší dimenzí Date nebo Date + hour → zobrazení se sečtou po týdnech
##   - po týdnech bez vedlejší dimenze (období přesně jeden týden) → přesné součty, nahradí pro ten týden ostatní data
## týdny: 1. týden = 1. ledna až první neděle, dál pondělí–neděle (stejně jako u Wikipedie)
## export má strop 100 000 řádků: chybějící řádky mají nanejvýš tolik zobrazení jako nejmenší řádek souboru;
## řádek (other) (limit kardinality GA) nemá datum, celý může patřit kterémukoli článku z období exportu;
## skript proto varuje u týdnů, kde by kvůli tomu mohl být první jiný článek

library(dplyr)
library(rvest)
library(curl)
library(jsonlite)

rok <- 2026

leden1 <- as.Date(sprintf("%d-01-01", rok))
prvni_pondeli <- leden1 - (as.integer(format(leden1, "%u")) - 1)
cislo_tydne <- function(den) as.integer(den - prvni_pondeli) %/% 7L + 1L
dnu_v_tydnu <- function(tyden) {
  pondeli <- prvni_pondeli + (tyden - 1L) * 7L
  as.integer(pmin(pondeli + 6L, as.Date(sprintf("%d-12-31", rok))) - pmax(pondeli, leden1)) + 1L
}

nacti <- function(soubor) {
  radky <- readLines(soubor, encoding = "UTF-8", warn = FALSE) # GA export nekončí novým řádkem
  hlavicka <- radky[startsWith(radky, "#")]
  obdobi <- as.Date(sub(".*: ", "", hlavicka[grepl("^# (Start|End) date", hlavicka)]), "%Y%m%d")
  d <- read.csv(text = radky[!startsWith(radky, "#")], colClasses = "character", check.names = FALSE)
  views <- as.numeric(d$Views)
  ostatni <- d[[1]] == "(other)"
  presne <- !startsWith(names(d)[2], "Date")
  if (presne && cislo_tydne(obdobi[1]) != cislo_tydne(obdobi[2])) stop(basename(soubor), ": export bez data musí pokrývat jediný týden")
  list(
    soubor = data.frame(soubor = basename(soubor), od = obdobi[1], do = obdobi[2], presne = presne, other = sum(views[ostatni])),
    data = data.frame(path = d[[1]], slot = if (presne) NA else d[[2]],
                      den = if (presne) obdobi[1] else as.Date(substr(d[[2]], 1, 8), "%Y%m%d"),
                      views = views, strop = if (presne) 0 else min(views[!ostatni]), presne = presne)[!ostatni, ]
  )
}

nactene <- lapply(list.files("../data/ga-pages", "\\.csv$", full.names = TRUE), nacti)

# měsíční exporty se nesmí překrývat mezi sebou, týdenní taky ne (jinak by se zobrazení sečetla dvakrát)
soubory <- bind_rows(lapply(nactene, `[[`, "soubor")) %>% arrange(presne, od)
prekryv <- soubory %>% group_by(presne) %>% filter(od <= lag(do))
if (nrow(prekryv)) stop("exporty v data/ga-pages/ se překrývají (", paste(prekryv$soubor, collapse = ", "), "), starou verzi smažte")

ostatni_v_tydnu <- function(tyden, presne) {
  s <- soubory[soubory$presne == presne, ]
  sum(s$other[cislo_tydne(s$od) <= tyden & cislo_tydne(s$do) >= tyden])
}

ga <- bind_rows(lapply(nactene, `[[`, "data")) %>%
  mutate(tyden = cislo_tydne(den)) %>%
  group_by(tyden) %>%
  filter(presne | !any(presne)) %>%
  mutate(sloty = n_distinct(slot), dny = if (presne[1]) dnu_v_tydnu(tyden[1]) else n_distinct(den)) %>%
  ungroup()

neuplne <- distinct(ga, tyden, dny) %>% filter(dny < dnu_v_tydnu(tyden))
if (nrow(neuplne)) message("neúplné týdny (týden: dní s daty): ", paste0(neuplne$tyden, ": ", neuplne$dny, collapse = ", "))

## články (cesta končí _RRMMDDHHMM_autor) bez živých přenosů (/online-…) a anketa Cimrman, or not? i s podstránkami;
## ne titulka, rubriky, počasí ani fotogalerie

tydny <- ga %>%
  mutate(path = sub("^/cimrman-or-not/.*", "/cimrman-or-not/", path)) %>%
  filter((grepl("_[0-9]{10}_[a-z0-9]+$", path) & !grepl("/online-", path)) | path == "/cimrman-or-not/") %>%
  group_by(tyden, path) %>%
  summarise(views = sum(views),
            max_views = views + (sloty[1] - n_distinct(slot)) * max(strop) + ostatni_v_tydnu(tyden[1], presne[1]),
            presne = presne[1], .groups = "drop_last") %>%
  arrange(desc(views), .by_group = TRUE)

# pro R/slovesa.R: 300 nejčtenějších článků každého týdne
write.csv(slice_head(tydny, n = 300) %>% ungroup() %>% select(tyden, path, views), "../data/clanky-tydny.csv", row.names = FALSE)

souboje <- tydny %>%
  filter(any(max_views[-1] >= views[1])) %>%
  summarise(od = format(prvni_pondeli + (tyden[1] - 1L) * 7L), prvni = views[1], druhy = views[2],
            other = ostatni_v_tydnu(tyden[1], presne[1]))
for (i in seq_len(nrow(souboje))) {
  with(souboje[i, ], message("týden ", tyden, " (od ", od, "): ", prvni, " vs. ", druhy, " zobrazení",
                            if (other > 0) paste0(", (other) v exportu ", other) else "",
                            " – pořadí může zvrátit ořez exportu, exportujte ten týden bez vedlejší dimenze"))
}

nejctenejsi <- slice(tydny, 1) %>% ungroup()

# prepareData.R bere i-tý řádek jako i-tý týden
stopifnot(identical(nejctenejsi$tyden, seq_len(max(nejctenejsi$tyden))))

## stáhni titulky a URL fotek (bez prohlížečového User-Agentu vrací irozhlas.cz 403)

ua <- "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"

nejctenejsi$url <- paste0("https://www.irozhlas.cz", nejctenejsi$path)

meta <- lapply(nejctenejsi$url, function(url) {
  page <- read_html(curl(url, handle = new_handle(useragent = ua)))
  og <- function(property) html_attr(html_element(page, sprintf('meta[property="og:%s"]', property)), "content")
  print(og("title"))
  c(title = og("title"), img = og("image"))
})

nejctenejsi$title <- sapply(meta, `[[`, "title")
nejctenejsi$img <- sapply(meta, `[[`, "img")

write(toJSON(select(nejctenejsi, url, title, img)), "../data/nejctenejsi.json")
