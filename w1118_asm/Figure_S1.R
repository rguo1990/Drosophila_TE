# Figure S1: Distribution of TE insertions
library(tidyverse)
library(patchwork)
library(colorspace)

output_dir <- path.expand("~/Downloads/ms_figure/github_code")
class_labels <- c(DNA = "TIR", LINE = "non-LTR", LTR = "LTR", RC = "RC")

# Input: 11-column TE annotation (no header)
te <- read.table("~/Downloads/TE_nearest_gene_exon_CDS_multi.txt", header = FALSE, sep = "\t", stringsAsFactors = FALSE, col.names = c("chr", "te_start", "te_end", "te_family", "te_score", "te_strand", "gene", "distance", "boolean_all", "CDS_overlap", "multi"))

te <- te %>%
  mutate(
    distance = as.numeric(distance),
    boolean_all = as.logical(boolean_all),
    CDS_overlap = as.logical(CDS_overlap),
    multi = as.logical(multi),
    te_class = sub("/.*", "", te_family),
    te_subclass = sub(".*/", "", te_family),
    location = case_when(
      !is.na(distance) & distance != 0 ~ "Intergenic",
      !is.na(distance) & distance == 0 & CDS_overlap %in% TRUE ~ "CDS",
      !is.na(distance) & distance == 0 & boolean_all %in% FALSE & CDS_overlap %in% FALSE ~ "UTRs",
      !is.na(distance) & distance == 0 & boolean_all %in% TRUE & CDS_overlap %in% FALSE ~ "Intronic",
      TRUE ~ NA_character_
    ),
    chr_label = case_when(
      chr == "DroRef.scaffold.1_RagTag" ~ "2L",
      chr == "DroRef.scaffold.2_RagTag" ~ "2R",
      chr == "DroRef.scaffold.3_RagTag" ~ "3L",
      chr == "DroRef.scaffold.4_RagTag" ~ "3R",
      chr == "DroRef.scaffold.6_RagTag" ~ "X",
      TRUE ~ NA_character_
    )
  )

# Check any unclassified TE rows before plotting.
if (any(is.na(te$location))) {
  warning(sum(is.na(te$location)), " TE rows could not be classified; excluded from panel B.")
}
print(te %>% count(location, .drop = FALSE))

chr_cols <- c("2L"="grey", "2R"="grey", "3L"="grey", "3R"="grey", "X"="grey")
loc_cols <- c("Intergenic"="grey", "Intronic"="grey", "CDS"="grey", "UTRs"="grey")
class_cols <- c("DNA"="#7CAE00", "LINE"="#00BFC4", "LTR"="#F8766D", "RC"="#C77CFF")

plot_theme <- theme_bw() + theme(
  panel.border = element_blank(), panel.grid = element_blank(), axis.line = element_line(colour = "black", linewidth = 0.7),
  axis.text = element_text(size = 16), axis.title = element_text(size = 22), plot.title = element_text(size = 20, face = "bold"),
  plot.tag = element_text(size = 34, face = "bold"), plot.margin = margin(6, 20, 9, 13),
  legend.position = "right", legend.title = element_text(size = 16), legend.text = element_text(size = 15), legend.key.size = grid::unit(22, "pt")
)

# (A) Chromosome distribution
p_chr <- te %>%
  count(chr_label) %>%
  mutate(chr_label = factor(chr_label, levels = c("2L", "2R", "3L", "3R", "X"))) %>%
  ggplot(aes(x = chr_label, y = n, fill = chr_label)) +
  geom_col(width = 0.7, show.legend = FALSE) +
  geom_text(aes(label = n), vjust = -0.4, size = 4.6) +
  scale_fill_manual(values = chr_cols) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.12))) +
  plot_theme +
  labs(title = "Chromosome distribution", x = "Chromosome", y = "Number of TEs")

# (B) Genomic location: mutually exclusive groups
location_order <- c("Intergenic", "Intronic", "CDS", "UTRs")
p_loc <- te %>%
  filter(!is.na(location)) %>%
  count(location) %>%
  mutate(location = factor(location, levels = location_order)) %>%
  ggplot(aes(x = location, y = n, fill = location)) +
  geom_col(width = 0.6, show.legend = FALSE) +
  geom_text(aes(label = n), vjust = -0.4, size = 4.6) +
  scale_fill_manual(values = loc_cols) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.12))) +
  plot_theme +
  labs(title = "Genomic location", x = "Genomic location", y = "Number of TEs")

# (C) TE class & family
subclass_map <- list(
  DNA = c("hAT-hobo", "TcMar-Tc1", "TcMar-Pogo", "CMC-Transib", "P"),
  LINE = c("I-Jockey", "R1", "I", "CR1", "R1-LOA"),
  LTR = c("Gypsy", "Pao", "Copia"),
  RC = c("Helitron")
)
family_cols <- unlist(lapply(names(subclass_map), function(cls) {
  subclasses <- subclass_map[[cls]]
  base_col <- class_cols[[cls]]
  amounts <- seq(-0.35, 0.45, length.out = length(subclasses))
  shades <- sapply(amounts, function(a) if (a < 0) darken(base_col, amount = -a) else lighten(base_col, amount = a))
  setNames(shades, subclasses)
}))
te_family_order <- unlist(subclass_map, use.names = FALSE)
class_order <- te %>% count(te_class) %>% arrange(desc(n)) %>% pull(te_class)
p_class <- te %>%
  count(te_class, te_subclass) %>%
  mutate(te_class = factor(te_class, levels = class_order), te_subclass = factor(te_subclass, levels = te_family_order)) %>%
  ggplot(aes(x = te_class, y = n, fill = te_subclass)) +
  geom_col(width = 0.7, colour = "white", linewidth = 0.3) +
  scale_x_discrete(labels = class_labels) +
  scale_fill_manual(values = family_cols[te_family_order], breaks = te_family_order, name = "TE family") +
  scale_y_continuous(expand = expansion(mult = c(0, 0.08))) +
  plot_theme +
  labs(title = "TE class & family", x = "TE class", y = "Number of TEs")

# (D) Distance distribution - intergenic only
te_intergenic <- te %>% filter(!is.na(distance), distance != 0, distance <= 50000)
p_dist <- ggplot(te_intergenic, aes(x = distance / 1000, fill = te_class)) +
  geom_histogram(binwidth = 2, colour = "white", linewidth = 0.2) +
  scale_fill_manual(values = class_cols, labels = class_labels, name = "TE class") +
  scale_x_continuous(expand = expansion(mult = c(0, 0.02))) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.08))) +
  plot_theme +
  theme(plot.margin = margin(20, 154, 6, 12), legend.box.spacing = grid::unit(25, "pt")) +
  labs(title = "Distance to nearest gene within 50 kb (intergenic TEs only)", x = "Distance (kb)", y = "Number of TEs")

p_final <- (p_chr | p_loc | p_class) / wrap_elements(full = p_dist + labs(tag = "D"), ignore_tag = TRUE) + plot_layout(heights = c(0.858, 1.142)) + plot_annotation(tag_levels = "A")
ggsave(file.path(output_dir, "Figure_S1.png"), plot = p_final, width = 6289, height = 3938, units = "px", dpi = 310, bg = "white")
