## kandidáti na nejčtenější článek české Wikipedie v každém týdnu
## zdroj: Wikimedia Pageviews API, denní žebříčky top 1000 (jen lidští čtenáři), sečtené po týdnech
## týdny: 1. týden = 1. ledna až první neděle, dál pondělí–neděle (jako ISO týdny v GA4)
## jen ukončené týdny (do poslední neděle, na konci roku do 31. prosince)
## výstup: data/wiki-kandidati.csv (5 nejčtenějších článků v týdnu) a data/vybrani.txt (řádek = týden);
## týdny, které už ve vybrani.txt jsou, se nemění (ruční výběr); chybějícím se doplní nejčtenější dosud nevybraný článek,
## ten je pak třeba ručně zkontrolovat

library(curl)
library(jsonlite)
library(dplyr)

args <- commandArgs(trailingOnly = TRUE)
rok <- if (length(args)) as.integer(args[1]) else 2026

ua <- "kalendarium-irozhlas (https://www.irozhlas.cz)"

posledni_nedele <- Sys.Date() - as.integer(format(Sys.Date(), "%u"))
dny <- seq(as.Date(sprintf("%d-01-01", rok)), min(as.Date(sprintf("%d-12-31", rok)), posledni_nedele), by = "day")
prvni_pondeli <- dny[1] - (as.integer(format(dny[1], "%u")) - 1)

## stránky, které nejsou články

neclanky <- "^(Hlavní_strana$|wiki\\.phtml$|(Speciální|Special|Wikipedie|Wikipedia|Soubor|File|Kategorie|Portál|Nápověda|Šablona|Uživatel|Uživatelka|Diskuse|Modul|MediaWiki)(_diskuse)?:)"

denni <- bind_rows(lapply(dny, function(den) {
  url <- paste0("https://wikimedia.org/api/rest_v1/metrics/pageviews/top/cs.wikipedia/all-access/", format(den, "%Y/%m/%d"))
  r <- curl_fetch_memory(url, handle = new_handle(useragent = ua))
  if (r$status_code == 404) { # např. 1. 1. 2019
    warning("žebříček chybí: ", den, call. = FALSE)
    return(NULL)
  }
  if (r$status_code != 200) stop(url, ": HTTP ", r$status_code)
  clanky <- fromJSON(rawToChar(r$content))$items$articles[[1]]
  data.frame(den = den, clanek = clanky$article, zobrazeni = clanky$views)
}))

kandidati <- denni %>%
  filter(!grepl(neclanky, clanek)) %>%
  mutate(tyden = as.integer(den - prvni_pondeli) %/% 7 + 1) %>%
  group_by(tyden, clanek) %>%
  summarise(od = min(den), do = max(den), zobrazeni = sum(zobrazeni), .groups = "drop_last") %>%
  slice_max(zobrazeni, n = 5, with_ties = FALSE) %>%
  mutate(poradi = row_number(), clanek = gsub("_", " ", clanek)) %>%
  ungroup() %>%
  select(tyden, poradi, clanek, zobrazeni)

write.csv(kandidati, "../data/wiki-kandidati.csv", row.names = FALSE)

vybrani_soubor <- "../data/vybrani.txt"
vybrani <- if (file.exists(vybrani_soubor)) readLines(vybrani_soubor, encoding = "UTF-8", warn = FALSE) else character()
for (t in setdiff(seq_len(max(kandidati$tyden)), seq_along(vybrani))) {
  moznosti <- kandidati$clanek[kandidati$tyden == t]
  vybrani[t] <- c(setdiff(moznosti, vybrani), moznosti)[1]
  message("týden ", t, ": doplněno „", vybrani[t], "“, zkontrolujte")
}
writeLines(vybrani, vybrani_soubor, useBytes = TRUE)
