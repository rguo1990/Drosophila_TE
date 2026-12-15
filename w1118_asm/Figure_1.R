# Figure 1: mean expression by tissue and TE class
library(dplyr)
library(stringr)
library(ggplot2)
library(grid)

output_dir <- path.expand("~/Downloads/ms_figure/github_code")
class_tests <- list()
filenames <- list.files("~/Downloads/PAGODA_correction_remove/", pattern = "[.]txt$")

sig_label <- function(p) {
  ifelse(p < 0.001, "***", ifelse(p < 0.01,  "**", ifelse(p < 0.05,  "*", "ns")))
}

filter_by_rnaseq_first <- function(data, name) {
  RNA.ls <- list.files("~/Downloads/RNA-seq/")
  if (paste0(name, ".txt") %in% RNA.ls) {
    message("Real RNA-seq file found for: ", name)
    filepath <- paste0("~/Downloads/RNA-seq/", name, ".txt")
    RNA <- read.csv(filepath, header = TRUE, sep = "\t")
    RNA %>% mutate(lower = tolower(current_symbol)) -> RNA.1
    data %>% mutate(lower = tolower(gene)) %>%
      filter(lower %in% RNA.1$lower) -> data.1
  } else {
    RNA.ls <- list.files("~/Downloads/RNA-seq/ML/")
    if (paste0(name, ".txt") %in% RNA.ls) {
      message("ML RNA-seq file found for: ", name)
      filepath <- paste0("~/Downloads/RNA-seq/ML/", name, ".txt")
      RNA <- read.csv(filepath, header = TRUE, sep = "\t")
      RNA %>% mutate(lower = tolower(x)) -> RNA.1
      data %>% mutate(lower = tolower(gene)) %>%
        filter(lower %in% RNA.1$lower) -> data.1
    }
  }
  if (!exists("data.1", inherits = FALSE)) stop("Missing RNA-seq data for ", name)
  return(data.1)
}

results <- read.csv("~/Downloads/gene_TE_20kb_window_one2one.1.csv")
TE.1 <- read.csv("~/Downloads/TE_nearest_gene_exon_CDS_multi.txt", sep = "\t", header = FALSE)
TE_keys <- c("seqid", "te_start", "te_end", "te_family", "te_score", "te_strand")
colnames(TE.1) <- c(TE_keys, "annotation_gene", "annotation_distance", "boolean_all", "CDS_overlap", "multi")
# Keep the original gene-distance pairs and use boolean_all for intronic classification.
results <- merge(results, TE.1[, c(TE_keys, "boolean_all")], by = TE_keys)

results_list <- vector("list", 13)
all_plot_df <- list()

tissue_order <- c("antenna", "haltere", "leg", "proboscis_maxillarypalps", "wing", "body", "body_wall", "head", "heart", "gut", "ovary", "testis", "male_reproductiveglands")

# Display labels: remove underscores from tissue names in plots
tissue_labels <- c("antenna" = "antenna", "haltere" = "haltere", "leg" = "leg", "proboscis_maxillarypalps" = "proboscis maxillary palps", "wing" = "wing", "body" = "body", "body_wall" = "body wall", "head" = "head", "heart" = "heart", "gut" = "gut", "ovary" = "ovary", "testis" = "testis", "male_reproductiveglands" = "male reproductive glands")

stopifnot(length(filenames) == 13, setequal(tolower(tools::file_path_sans_ext(filenames)), tissue_order))
for (jj in seq_along(filenames)) {

  filename <- filenames[jj]
  name <- str_split_i(filename, "\\.", 1)
  path <- paste0("~/Downloads/PAGODA_correction_remove/", filename)
  data.1 <- read.csv(path, header = TRUE, sep = "\t")
  print(name)

  data.2 <- filter_by_rnaseq_first(data.1, name = name)
  results_keyed <- results %>%
    mutate(gene_key = tolower(trimws(gene))) %>%
    select(-gene)

  data_keyed <- data.2 %>%
    mutate(gene_key = tolower(trimws(gene)))

  TE.2 <- merge(results_keyed, data_keyed, by = "gene_key")
  TE.2 %>%
    filter(seqid != "DroRef.scaffold.5_RagTag") %>%
    filter(gene  != "NA") %>%
    mutate(distance = as.numeric(distance), mean = as.numeric(mean), fano = as.numeric(fano)) %>%
    filter(!is.na(distance), !is.na(mean), !is.na(fano)) -> TE.3

  n_pagoda <- n_distinct(tolower(trimws(data.1$gene)))
  n_after_rnaseq <- n_distinct(tolower(trimws(data.2$gene)))
  n_rows_after_rnaseq <- nrow(data.2)

  cat(name, ": PAGODA genes =", n_pagoda, ", RNA-seq filtered genes =", n_after_rnaseq, ", RNA-seq filtered rows =", n_rows_after_rnaseq, "\n")
  control_df <- data.2 %>%
    mutate(mean = as.numeric(mean), fano = as.numeric(fano)) %>%
    filter(!is.na(mean), !is.na(fano)) %>%
    mutate(group = "Background genes")
  intronic_df <- TE.3 %>%
    filter(distance == 0 & boolean_all == TRUE) %>%
    mutate(group = "Genes with intronic TEs")
  intergenic_df <- TE.3 %>%
    filter(distance > 0) %>%
    mutate(group = "Genes with intergenic TEs")

  cat("Control n =",    length(unique(control_df$gene)),    "\n")
  cat("Intronic n =",   length(unique(intronic_df$gene)),   "\n")
  cat("Intergenic n =", length(unique(intergenic_df$gene)), "\n")

  if (nrow(intronic_df) < 2 || nrow(intergenic_df) < 2) {
    warning(paste("Skipping", name, "- insufficient genes in one or more groups"))
    next
  }
  wt_mean_ctrl_vs_intr <- wilcox.test(control_df$mean,   intronic_df$mean)
  wt_mean_ctrl_vs_inter <- wilcox.test(control_df$mean,   intergenic_df$mean)
  wt_mean_intr_vs_inter <- wilcox.test(intronic_df$mean,  intergenic_df$mean)
  med_mean_control <- median(control_df$mean,    na.rm = TRUE)
  med_mean_intronic <- median(intronic_df$mean,   na.rm = TRUE)
  med_mean_intergenic <- median(intergenic_df$mean, na.rm = TRUE)
  results_list[[jj]] <- data.frame(tissue = str_to_upper(name), n_control = length(unique(control_df$gene)), n_intronic = length(unique(intronic_df$gene)), n_intergenic = length(unique(intergenic_df$gene)), med_mean_control = round(med_mean_control,    4), med_mean_intronic = round(med_mean_intronic,   4), med_mean_intergenic = round(med_mean_intergenic, 4), p_mean_ctrl_vs_intr = signif(wt_mean_ctrl_vs_intr$p.value,  3), sig_mean_ctrl_vs_intr = sig_label(wt_mean_ctrl_vs_intr$p.value), p_mean_ctrl_vs_inter = signif(wt_mean_ctrl_vs_inter$p.value, 3), sig_mean_ctrl_vs_inter = sig_label(wt_mean_ctrl_vs_inter$p.value), p_mean_intr_vs_inter = signif(wt_mean_intr_vs_inter$p.value, 3), sig_mean_intr_vs_inter = sig_label(wt_mean_intr_vs_inter$p.value)
  )
  plot_df_mean <- bind_rows(control_df    %>% dplyr::select(mean, group), intronic_df   %>% dplyr::select(mean, group), intergenic_df %>% dplyr::select(mean, group)
  ) %>% mutate(tissue = name) %>%
    mutate(group = factor(group, levels = c("Background genes", "Genes with intronic TEs", "Genes with intergenic TEs")))

  all_plot_df[[jj]] <- plot_df_mean

  # Compare each TE class with the same background used in panel B.
  for (tc in c("DNA", "LINE", "LTR")) {
    inter <- intergenic_df$mean[sub("/.*", "", intergenic_df$te_family) == tc]
    intr <- intronic_df$mean[sub("/.*", "", intronic_df$te_family) == tc]
    p <- c(wilcox.test(inter, control_df$mean)$p.value, wilcox.test(intr, control_df$mean)$p.value, wilcox.test(intr, inter)$p.value)
    class_tests[[paste(name, tc)]] <- data.frame(tissue = tolower(name), type = tc, comparison = 1:3, p = p)
  }
}

summary_table <- bind_rows(results_list)

# Panel A uses head expression from the original density data.
jj <- match("head.txt", filenames)
filename <- filenames[jj]
name <- str_split_i(filename, "\\.", 1)
path <- paste0("~/Downloads/PAGODA_correction/", filename)
data.1 <- read.csv(path, header = TRUE, sep = "\t")
data.2 <- filter_by_rnaseq_first(data.1, name = name)

TE.2 <- merge(results, data.2, by = "gene")
TE.2 %>%
  filter(seqid != "DroRef.scaffold.5_RagTag") %>%
  filter(gene  != "NA") %>%
  mutate(distance = as.numeric(distance), mean = as.numeric(mean), fano = as.numeric(fano)) %>%
  filter(!is.na(distance), !is.na(mean), !is.na(fano)) -> TE.3

control_df <- data.2 %>%
  mutate(mean = as.numeric(mean), fano = as.numeric(fano)) %>%
  filter(!is.na(mean), !is.na(fano)) %>%
  mutate(group = "Background genes")

intronic_df <- TE.3 %>%
  filter(distance == 0 & boolean_all == TRUE) %>%
  mutate(group = "Genes with intronic TEs")

intergenic_df <- TE.3 %>%
  filter(distance > 0) %>%
  mutate(group = "Genes with intergenic TEs")

wt_mean_ctrl_vs_intr <- wilcox.test(control_df$mean,  intronic_df$mean)
wt_mean_ctrl_vs_inter <- wilcox.test(control_df$mean,  intergenic_df$mean)
wt_mean_intr_vs_inter <- wilcox.test(intronic_df$mean, intergenic_df$mean)

med_mean_control <- median(control_df$mean,    na.rm = TRUE)
med_mean_intronic <- median(intronic_df$mean,   na.rm = TRUE)
med_mean_intergenic <- median(intergenic_df$mean, na.rm = TRUE)

plot_df_mean <- bind_rows(control_df    %>% select(mean, group), intronic_df   %>% select(mean, group), intergenic_df %>% select(mean, group)) %>%
  mutate(group = factor(group, levels = c("Background genes", "Genes with intronic TEs", "Genes with intergenic TEs")))

cols <- c("Background genes" = "#A8A8A8", "Genes with intronic TEs" = "#90EE90", "Genes with intergenic TEs" = "#228B22")

# Use a common legend order while preserving the original density layer order.
cols <- cols[c(1, 3, 2)]
p_mean <- ggplot(plot_df_mean, aes(x = log(mean), fill = group, colour = group)) +
  geom_density(alpha = 0.35, linewidth = 0.42) +
  geom_vline(xintercept = log(c(med_mean_control, med_mean_intergenic, med_mean_intronic)), colour = unname(cols), linetype = "dashed", linewidth = 0.38) +
  scale_fill_manual(values = cols) + scale_colour_manual(values = cols) +
  scale_x_continuous(breaks = c(-8, -4, 0)) + scale_y_continuous(breaks = (0:3) / 10) +
  labs(x = "Mean expression (log)", y = "Density") + theme_classic(base_size = 16) +
  theme(legend.position = "none", axis.text = element_text(size = 14), axis.title.y = element_text(margin = margin(r = 21)), axis.line = element_line(linewidth = 0.25))

# Panel B: share point positions and full-data medians between both views.
combined_df <- bind_rows(all_plot_df) %>% mutate(group = factor(group, levels = names(cols)), tissue = factor(tolower(tissue), levels = tissue_order))
stopifnot(!anyNA(combined_df$tissue), all(combined_df$mean > 0), nrow(summary_table) == 13)
dodge_width <- 0.7
set.seed(1)
combined_df <- combined_df %>% mutate(x = as.numeric(tissue) + (as.numeric(group) - 2) * dodge_width / 3, jitter_x = x + runif(n(), -0.028, 0.028))
median_df <- combined_df %>% group_by(tissue, group, x) %>% summarise(med = median(mean, na.rm = TRUE), .groups = "drop")
sig_brackets <- summary_table %>% mutate(x = match(tolower(tissue), tissue_order), left = x - dodge_width / 3, right = x + dodge_width / 3)
sig_brackets <- bind_rows(with(sig_brackets, data.frame(a = left, b = x, y = 2.18, label = sig_mean_ctrl_vs_inter)),
                          with(sig_brackets, data.frame(a = x, b = right, y = 3.72, label = sig_mean_intr_vs_inter)),
                          with(sig_brackets, data.frame(a = left, b = right, y = 5.26, label = sig_mean_ctrl_vs_intr)))
strip <- ggplot() +
  geom_point(data = combined_df, aes(jitter_x, log(mean), colour = group), size = 1.04, stroke = 0, alpha = 0.25) +
  geom_segment(data = median_df, aes(x = x - 0.1, xend = x + 0.1, y = log(med), yend = log(med)), linewidth = 0.96) +
  scale_colour_manual(values = cols) + scale_x_continuous(breaks = 1:13, labels = unname(tissue_labels)) +
  labs(x = NULL, y = "Mean expression (log)") + theme_classic(base_size = 16) +
  theme(legend.position = "none", axis.text = element_text(size = 14, colour = "black"), axis.text.x = element_text(angle = 45, hjust = 1), axis.line = element_line(linewidth = 0.25))
blue <- "#567589"
p_all_mean <- strip +
  annotate("rect", xmin = 0.4, xmax = 13.6, ymin = -5, ymax = -1, fill = NA, colour = blue, linetype = "dashed", linewidth = 0.5) +
  geom_segment(data = sig_brackets, aes(x = a, xend = b, y = y, yend = y), linewidth = 0.27) +
  geom_segment(data = sig_brackets, aes(x = a, xend = a, y = y, yend = y - 0.32), linewidth = 0.27) +
  geom_segment(data = sig_brackets, aes(x = b, xend = b, y = y, yend = y - 0.32), linewidth = 0.27) +
  geom_text(data = sig_brackets, aes((a + b) / 2, y + 0.39, label = label), size = 4.45) +
  scale_y_continuous(breaks = seq(-10, 5, 5)) + coord_cartesian(xlim = c(0.4, 13.6), ylim = c(-12.55, 6.45), expand = FALSE, clip = "off")
p_zoom <- strip + coord_cartesian(xlim = c(0.4, 13.6), ylim = c(-5, -1), expand = FALSE) +
  scale_y_continuous(breaks = seq(-5, -1, 0.5), labels = function(x) as.character(x)) +
  theme(axis.text.x = element_blank(), axis.ticks.x = element_blank(), axis.line = element_blank(), panel.border = element_rect(fill = NA, colour = blue, linewidth = 0.4))

# Panel C: map the raw two-sided Wilcoxon p-values to a logarithmic colour scale.
heat <- bind_rows(class_tests) %>% mutate(x = 1299 + 108.3 * (match(tissue, tissue_order) - 1), y = 403 + 156 * (match(type, c("DNA", "LINE", "LTR")) - 1) + 46 * (comparison - 1), score = pmin(-log10(p), 29), stars = ifelse(p < 0.05, sig_label(p), ""))
palette_p <- colorRampPalette(c("#EFF7F1", "#1D7041"))(291)
comparisons <- c("Intergenic vs background", "Intronic vs background", "Intronic vs intergenic")

# Position plot panels independently of their axis label widths.
W <- 3048
H <- 3295
place_plot <- function(plot, x, y, w, h) {
  g <- ggplotGrob(plot)
  panel <- g$layout[g$layout$name == "panel", ]
  g$widths[panel$l] <- unit(w / 200, "in")
  g$heights[panel$t] <- unit(h / 200, "in")
  left <- unit(x / 200, "in") - sum(g$widths[seq_len(panel$l - 1)])
  top <- unit((H - y) / 200, "in") + sum(g$heights[seq_len(panel$t - 1)])
  pushViewport(viewport(x = left, y = top, width = sum(g$widths), height = sum(g$heights), just = c("left", "top")))
  grid.draw(g)
  popViewport()
}
label <- function(txt, x, y, size = 14.4, just = "left", bold = FALSE, angle = 0, colour = "#19221D") {
  grid.text(txt, x / W, 1 - y / H, just = c(just, "centre"), rot = angle, gp = gpar(fontsize = size, fontface = if (bold) "bold" else "plain", col = colour))
}
box_at <- function(x, y, w, h, fill, border = NA, lw = 0.55) grid.rect(x / W, 1 - y / H, w / W, h / H, gp = gpar(fill = fill, col = border, lwd = lw))
draw_figure <- function() {
  grid.newpage()
  place_plot(p_mean, 275, 359, 691, 594)
  place_plot(p_all_mean, 258, 1473, 2737, 767)
  place_plot(p_zoom, 258, 2717, 2737, 417)
  label(c("A", "B", "C"), c(21, 21, 984), c(41, 1304, 41), 26, bold = TRUE, colour = "black")
  label("zoomed-in median bars", 258, 2664, 16, bold = TRUE)
  box_at(223, c(150, 212, 274), 32, 32, adjustcolor(cols, alpha.f = 0.35), cols, 1.2)
  label(names(cols), 253, c(150, 212, 274))
  box_at(1653, 1395, 1661, 65, NA, "#555555", 0.8)
  grid.circle(c(869, 1341, 1948) / W, 1 - 1395 / H, r = 14.4 / W, gp = gpar(fill = cols, col = NA))
  label(names(cols), c(937, 1410, 2017), 1395, colour = "black")
  label("p value", 1391, 210)
  grid.raster(as.raster(matrix(rev(palette_p), nrow = 1)), 1957 / W, 1 - 212 / H, 807 / W, 17 / H)
  label(c("1e-29", "1e-23", "1e-17", "1e-12", "1e-6", "1"), 2360 - 807 * c(29, 23, 17, 12, 6, 0) / 29, 258, just = "centre")
  box_at(heat$x, heat$y, 103.5, 43, palette_p[1 + round(10 * heat$score)], ifelse(heat$p < 0.05, "#506456", NA))
  label(heat$stars, heat$x, heat$y + 4, 9, "centre", TRUE, colour = ifelse(heat$score > 20, "white", "#19221D"))
  label(c("TIR", "non-LTR", "LTR"), 1220, c(449, 605, 761), just = "right", colour = "#505050")
  label(rep(comparisons, 3), 2675, rep(c(403, 559, 715), each = 3) + rep(c(0, 46, 92), 3), 10.4)
  label(unname(tissue_labels), 1299 + 108.3 * (0:12), 861, just = "right", angle = 48)
}
ragg::agg_png(file.path(output_dir, "Figure_1.png"), width = 4725, height = 5109, res = 310, background = "white")
draw_figure()
dev.off()
