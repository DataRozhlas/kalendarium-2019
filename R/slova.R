## o čem se psalo: podstatná a vlastní jména typická pro každý týden
## zdroj: titulky a perexy 200 nejčtenějších článků iROZHLAS.cz v týdnu (data/clanky-tydny.csv z nejctenejsi.R),
## stažené z webu do data/clanky-titulky.csv (cache, stahují se jen chybějící)
## slovní druhy a základní tvary určuje UDPipe 2 (ÚFAL MFF UK, model czech, licence CC BY-NC-SA)
## váha výskytu = odmocnina zobrazení článku (jeden hodně čtený článek nepřebije zbytek týdne)
## typičnost: podíl slova v týdnu × log(podíl v týdnu / podíl v celém roce); slovo musí být v týdnu aspoň 3× častější
## než za rok a aspoň ve dvou článcích; z vlastních jmen jdoucích po sobě se počítá jen poslední („Petr Macinka“ → Macinka),
## aby se křestní jména nepočítala zvlášť; obecná slova bez obsahu se vynechávají
## ruční úpravy v data/slova-upravy.csv: co v týdnu zobrazit místo slova („syndrom“ → „Downův syndrom“);
## prázdné „zobrazit“ slovo vynechá a nahradí ho další v pořadí
## každé slovo odkazuje na nejčtenější článek týdne, ve kterém se vyskytuje; upravené slovo na nejčtenější článek,
## jehož titulek nebo perex navíc odpovídá regulárnímu výrazu „vzor“
## rozbor titulků z UDPipe se ukládá do data/clanky-slova.csv (cache, posílají se jen nové články)
## výstup: data/slova.json ({"1": {"clanky": [{"path", "title"}, …], "seznam": [{"lemma", "score": 0–1, "clanek": index od 0}, …]}, …})

library(dplyr)
library(curl)
library(jsonlite)
library(rvest)

N_CLANKU <- 200
N_SLOV <- 15
MIN_LIFT <- 3
PRAZDNA <- c("muž", "žena", "člověk", "lidé", "dítě", "rok", "den", "týden", "měsíc", "doba", "čas", "život", "procento",
             "způsob", "forma", "část", "případ", "věc", "místo", "počet", "konec", "začátek", "milion", "miliarda", "koruna",
             "spousta", "výsledek", "kilometr", "metr", "litr", "kilogram", "hodina", "minuta",
             "leden", "únor", "březen", "duben", "květen", "červen", "červenec", "srpen", "září", "říjen", "listopad", "prosinec",
             "pondělí", "úterý", "středa", "čtvrtek", "pátek", "sobota", "neděle",
             "server", "web", "Irozhlas.cz", "moci", "minus", "stupeň", "období", "možnost", "typ")
ua <- "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"

clanky <- read.csv("../data/clanky-tydny.csv", stringsAsFactors = FALSE) %>%
  group_by(tyden) %>%
  slice_max(views, n = N_CLANKU, with_ties = FALSE) %>%
  ungroup()

## titulky a perexy

cache_soubor <- "../data/clanky-titulky.csv"
cache <- if (file.exists(cache_soubor)) {
  read.csv(cache_soubor, stringsAsFactors = FALSE, encoding = "UTF-8")
} else {
  data.frame(path = character(), title = character(), description = character())
}

stazene <- list()
pool <- new_pool(host_con = 6)
invisible(lapply(setdiff(unique(clanky$path), cache$path), function(p) {
  curl_fetch_multi(paste0("https://www.irozhlas.cz", p), pool = pool, handle = new_handle(useragent = ua),
    done = function(r) {
      if (r$status_code != 200) return(message(p, ": HTTP ", r$status_code))
      page <- read_html(r$content)
      og <- function(property) html_attr(html_element(page, sprintf('meta[property="og:%s"]', property)), "content")
      stazene[[p]] <<- data.frame(path = p, title = og("title"), description = og("description"))
    },
    fail = function(e) message(p, ": ", e))
}))
multi_run(pool = pool)
cache <- bind_rows(c(list(cache), unname(stazene)))
write.csv(cache, cache_soubor, row.names = FALSE, fileEncoding = "UTF-8")

## podstatná a vlastní jména v titulku a perexu (jeden článek = jeden řádek = jedna „věta“ pro UDPipe)

texty <- cache %>%
  filter(path %in% clanky$path) %>%
  mutate(text = gsub("\\s+", " ", paste(coalesce(title, ""), coalesce(description, "")))) %>%
  filter(text != " ")

udpipe <- function(radky) {
  h <- handle_setform(new_handle(), model = "czech", tokenizer = "presegmented", tagger = "", data = paste(radky, collapse = "\n"))
  r <- curl_fetch_memory("https://lindat.mff.cuni.cz/services/udpipe/api/process", handle = h)
  if (r$status_code != 200) stop("UDPipe: HTTP ", r$status_code)
  conllu <- strsplit(fromJSON(rawToChar(r$content))$result, "\n")[[1]]
  veta <- cumsum(startsWith(conllu, "# sent_id"))
  tokeny <- strsplit(conllu, "\t")
  ok <- lengths(tokeny) == 10
  t <- do.call(rbind, tokeny[ok])
  data.frame(veta = veta[ok], id = suppressWarnings(as.integer(t[, 1])), lemma = t[, 3], upos = t[, 4]) %>%
    filter(!is.na(id)) %>% # bez řádků víceslovných tokenů („1-2“)
    mutate(dalsi_jmeno = upos == "PROPN" & lag(upos, default = "") == "PROPN" &
             veta == lag(veta, default = -1L) & id == lag(id, default = -1L) + 1L,
           skupina = cumsum(!dalsi_jmeno)) %>%
    filter(upos %in% c("NOUN", "PROPN")) %>%
    group_by(veta, skupina) %>%
    summarise(lemma = lemma[n()], .groups = "drop") %>%
    select(veta, lemma)
}

# cache: jeden řádek na článek, slova oddělená svislítkem
slova_soubor <- "../data/clanky-slova.csv"
slova_cache <- if (file.exists(slova_soubor)) {
  read.csv(slova_soubor, stringsAsFactors = FALSE, encoding = "UTF-8")
} else {
  data.frame(path = character(), lemmata = character())
}
nove <- filter(texty, !path %in% slova_cache$path)
davky <- split(seq_len(nrow(nove)), ceiling(seq_len(nrow(nove)) / 500))
slova_cache <- bind_rows(c(list(slova_cache), lapply(davky, function(i) {
  s <- udpipe(nove$text[i])
  data.frame(path = nove$path[i][s$veta], lemma = s$lemma) %>%
    group_by(path) %>%
    summarise(lemmata = paste(lemma, collapse = "|"))
})))
write.csv(slova_cache, slova_soubor, row.names = FALSE, fileEncoding = "UTF-8")

v_tydnech <- filter(slova_cache, path %in% clanky$path)
rozdelena <- strsplit(v_tydnech$lemmata, "|", fixed = TRUE)
slova <- data.frame(path = rep(v_tydnech$path, lengths(rozdelena)), lemma = unlist(rozdelena)) %>%
  filter(!lemma %in% PRAZDNA, nchar(lemma) > 1)

## typičnost pro týden oproti celému roku

vyskyty <- clanky %>%
  mutate(w = sqrt(views)) %>%
  inner_join(slova, by = "path", relationship = "many-to-many") %>%
  group_by(tyden, lemma) %>%
  summarise(w = sum(w), clanku = n_distinct(path), .groups = "drop")

upravy <- read.csv("../data/slova-upravy.csv", stringsAsFactors = FALSE, encoding = "UTF-8", colClasses = c("integer", "character", "character", "character"))

rok <- vyskyty %>% group_by(lemma) %>% summarise(p_rok = sum(w)) %>% mutate(p_rok = p_rok / sum(p_rok))

typicka <- vyskyty %>%
  group_by(tyden) %>%
  mutate(p = w / sum(w)) %>%
  inner_join(rok, by = "lemma") %>%
  mutate(lift = p / p_rok, score = p * log(lift)) %>%
  filter(clanku >= 2, lift >= MIN_LIFT) %>%
  anti_join(filter(upravy, zobrazit == ""), by = c("tyden", "lemma")) %>%
  slice_max(score, n = N_SLOV, with_ties = FALSE) %>%
  mutate(score = round(score / max(score), 3)) %>%
  ungroup()

# odkaz: nejčtenější článek týdne se slovem
odkazy <- clanky %>%
  inner_join(distinct(slova), by = "path", relationship = "many-to-many") %>%
  inner_join(distinct(cache, path, .keep_all = TRUE), by = "path") %>%
  left_join(upravy, by = c("tyden", "lemma")) %>%
  filter(is.na(vzor) | mapply(grepl, paste0("(*UCP)", coalesce(vzor, "")), paste(title, description), perl = TRUE)) %>% # UCP: \w i s diakritikou
  group_by(tyden, lemma) %>%
  slice_max(views, n = 1, with_ties = FALSE) %>%
  ungroup() %>%
  select(tyden, lemma, zobrazit, path, title)

# úprava, která se nepoužije nebo nemá odpovídající článek, je nejspíš překlep nebo zastarala po novém exportu
bez_clanku <- typicka %>% anti_join(odkazy, by = c("tyden", "lemma"))
if (nrow(bez_clanku)) stop("žádný článek neodpovídá vzoru: ", paste(bez_clanku$tyden, bez_clanku$lemma, collapse = ", "))
nepouzite <- upravy %>% filter(zobrazit != "") %>% anti_join(typicka, by = c("tyden", "lemma"))
if (nrow(nepouzite)) message("nepoužité úpravy: ", paste(nepouzite$tyden, nepouzite$lemma, collapse = ", "))

typicka <- typicka %>%
  inner_join(odkazy, by = c("tyden", "lemma")) %>%
  mutate(lemma = coalesce(zobrazit, lemma))

# každý článek v týdnu jen jednou, slova na něj odkazují indexem (menší js/data.js)
export <- lapply(split(typicka, typicka$tyden), function(t) {
  clanky_tydne <- distinct(t, path, title)
  list(clanky = clanky_tydne, seznam = transmute(t, lemma, score, clanek = match(path, clanky_tydne$path) - 1L))
})
write(toJSON(export), "../data/slova.json")
