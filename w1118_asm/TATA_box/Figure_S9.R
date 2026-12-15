# Figure S9: Predicted promoter TATA boxes by tissue and gene group
library(dplyr)
library(ggplot2)

output_dir <- path.expand("~/Downloads/ms_figure/github_code")
tissues <- c("antenna", "haltere", "leg", "proboscis_MaxillaryPalps", "wing", "body", "body_wall", "head", "heart", "gut", "ovary", "testis", "male_ReproductiveGlands")
tissue_labels <- tolower(gsub("_", " ", gsub("([a-z])([A-Z])", "\\1 \\2", tissues)))
sig_label <- function(p) ifelse(p < 0.001, "***", ifelse(p < 0.01, "**", ifelse(p < 0.05, "*", "ns")))
cols <- c("Intergenic TE-adjacent genes" = "#1B9E77", "Background genes" = "#A8A8A8")

data.1 <- read.delim("~/Documents/UCI/SingleCell/TATA/giant_gene_tissue_TE_table_BG3_S2_color_code_ISO1_TATA.tsv", quote = "")
stopifnot(!anyDuplicated(data.1[c("tissue", "genes")]), is.logical(data.1$TATA), is.logical(data.1$TE_status))

# Exclude overlapping and RC-associated TEs. Omit missing TATA predictions from both denominators.
data.2 <- data.1 %>%
  filter(!is.na(TATA), !TE_status | (TE_status & TE_distance > 0 & TE_class != "RC")) %>%
  mutate(tissue = factor(tissue, tissues, tissue_labels), group = factor(TE_status, c(TRUE, FALSE), names(cols)))
stopifnot(!anyNA(data.2$tissue), all(table(data.2$tissue, data.2$group) > 0))

plot_df <- data.2 %>% group_by(tissue, group) %>% summarise(n_TATA = sum(TATA), total = n(), percent = 100 * n_TATA / total, .groups = "drop")
plot_df <- plot_df %>% mutate(x = as.numeric(tissue) + ifelse(group == names(cols)[1], -0.188, 0.188))

# Unadjusted two-sided Fisher exact tests within tissues.
sig_df <- plot_df %>% group_by(tissue) %>%
  summarise(p = fisher.test(cbind(n_TATA, total - n_TATA))$p.value, y = max(percent) + 0.48, .groups = "drop") %>%
  mutate(x = as.numeric(tissue), label = sig_label(p))

p <- ggplot(plot_df, aes(x, percent, fill = group)) +
  geom_col(width = 0.34) +
  geom_segment(data = sig_df, aes(x = x - 0.188, xend = x + 0.188, y = y, yend = y), inherit.aes = FALSE, linewidth = 0.43) +
  geom_segment(data = sig_df, aes(x = x - 0.188, xend = x - 0.188, y = y, yend = y - 0.11), inherit.aes = FALSE, linewidth = 0.43) +
  geom_segment(data = sig_df, aes(x = x + 0.188, xend = x + 0.188, y = y, yend = y - 0.11), inherit.aes = FALSE, linewidth = 0.43) +
  geom_text(data = sig_df, aes(x, y + 0.14, label = label), inherit.aes = FALSE, vjust = 0, size = 3.1) +
  scale_fill_manual(values = cols) +
  scale_x_continuous(breaks = seq_along(tissues), labels = tissue_labels, expand = expansion(add = 0.6)) +
  scale_y_continuous(limits = c(0, ceiling(max(sig_df$y) + 0.55)), breaks = seq(0, 20, 2), expand = expansion(mult = c(0, 0.01))) +
  labs(x = "Tissue", y = "Genes with a predicted promoter TATA box (%)", fill = "Gene group") +
  theme_classic(base_size = 11) +
  theme(legend.position = "top", axis.text = element_text(colour = "black"), axis.text.x = element_text(angle = 45, hjust = 1),
        axis.line = element_line(linewidth = 0.6), plot.margin = margin(5.5, 7, 5.5, 5.5))

ggsave(file.path(output_dir, "Figure_S9.png"), p, width = 11, height = 5, dpi = 600, bg = "white")
