## denní návštěvnost ručně vybraných článků Wikipedie (data/vybrani.txt, řádek = týden) od 1. ledna do poslední neděle
## zdroj: Wikimedia Pageviews API (jen lidští čtenáři); výstup data/data.json pro wiki-timeline.R a prepareData.R
## formát: [[titul, {"MMDD": zobrazení, …}], …]

library(curl)
library(jsonlite)

args <- commandArgs(trailingOnly = TRUE)
rok <- if (length(args)) as.integer(args[1]) else 2026

ua <- "kalendarium-irozhlas (https://www.irozhlas.cz)"

posledni_nedele <- Sys.Date() - as.integer(format(Sys.Date(), "%u"))
do <- format(min(as.Date(sprintf("%d-12-31", rok)), posledni_nedele), "%Y%m%d")

vybrani <- readLines("../data/vybrani.txt", encoding = "UTF-8")

wiki <- lapply(vybrani, function(titul) {
  url <- paste0("https://wikimedia.org/api/rest_v1/metrics/pageviews/per-article/cs.wikipedia/all-access/user/",
                URLencode(gsub(" ", "_", titul), reserved = TRUE),
                "/daily/", rok, "0101/", do)
  r <- curl_fetch_memory(url, handle = new_handle(useragent = ua))
  if (r$status_code != 200) stop(titul, ": HTTP ", r$status_code)
  dny <- fromJSON(rawToChar(r$content))$items
  list(titul, as.list(setNames(dny$views, substr(dny$timestamp, 5, 8))))
})

write(toJSON(wiki, auto_unbox = TRUE), "../data/data.json")
