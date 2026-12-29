## složí data pro článek do js/data.js
## vstupy: data/nejctenejsi.json (nejctenejsi.R), data/data.json (wiki-data.R), data/slova.json (slova.R),
## data/text.txt (texty, řádek = týden)
## u Wikipedie jde do článku i denní návštěvnost od 1. ledna (graf kreslí js/script.js)

library(jsonlite)

args <- commandArgs(trailingOnly = TRUE)
rok <- if (length(args)) as.integer(args[1]) else 2026

ir <- fromJSON("../data/nejctenejsi.json")
wikidata <- fromJSON("../data/data.json", simplifyVector = FALSE)
wiki <- sapply(wikidata, `[[`, 1)

# API vynechává dny bez návštěv: řady se doplní nulami a srovnají na poslední den s daty
den <- function(mmdd) as.integer(as.Date(paste0(rok, mmdd), "%Y%m%d") - as.Date(sprintf("%d-01-01", rok))) + 1L
dnu <- max(den(unlist(lapply(wikidata, function(x) names(x[[2]])))))
navstevy <- lapply(wikidata, function(x) {
  v <- integer(dnu)
  v[den(names(x[[2]]))] <- as.integer(unlist(x[[2]]))
  v
})
slova <- fromJSON("../data/slova.json", simplifyVector = FALSE)
text <- gsub("\\s+", " ", trimws(readLines("../data/text.txt", encoding = "UTF-8", warn = FALSE)))

tydnu <- nrow(ir)
if (length(wiki) != tydnu) stop("nejctenejsi.json má ", tydnu, " týdnů, data.json ", length(wiki))
if (length(text) != tydnu) message("data/text.txt má ", length(text), " textů na ", tydnu, " týdnů, chybějící zůstanou prázdné")
bez_slov <- setdiff(as.character(seq_len(tydnu)), names(slova))
if (length(bez_slov)) message("data/slova.json nemá slova pro týdny ", paste(bez_slov, collapse = ", "))
text <- c(text, rep("", tydnu))[seq_len(tydnu)]

export <- lapply(seq_len(tydnu), function(i) list(
  text = text[i],
  wiki = list(title = wiki[i], views = navstevy[[i]]),
  ir = list(url = ir$url[i], title = ir$title[i], img = ir$img[i]),
  slova = if (is.null(slova[[as.character(i)]])) list(clanky = list(), seznam = list()) else slova[[as.character(i)]]
))
names(export) <- paste0("week", seq_len(tydnu))

writeLines(c(paste0("const data = ", toJSON(export, auto_unbox = TRUE, pretty = TRUE), ";"), "", "export default data;"),
           "../js/data.js", useBytes = TRUE)
