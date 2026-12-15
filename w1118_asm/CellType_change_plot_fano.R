library(dplyr)
library(ggplot2)

# Use the cell-type summary, with one row per tissue and cell type.
input_file <- "~/Downloads/summary_fano_by_celltype_pagoda.csv"
if (!file.exists(input_file)) stop("Run CellType_change_fano.R with by_cell_type <- TRUE first to create ", input_file)
df <- read.csv(input_file)
df <- df %>% filter(!is.na(cell_type), cell_type != "artefact") %>%
  mutate(relative_change = (med_fano_intergenic - med_fano_control) / med_fano_control) %>% filter(is.finite(relative_change))

# ── Tissue groups ─────────────────────────────────────────────────────────────
groups <- list(
  appendages  = c("antenna", "haltere", "leg", "proboscis_MaxillaryPalps", "wing"),
  body        = c("body", "body_wall", "head", "heart", "gut"),
  reproductive= c("ovary", "testis", "male_ReproductiveGlands")
)

# Accept both the original file names and the space-separated tissue labels.
all_tissues <- c(groups$appendages, groups$body, groups$reproductive)
tissue_key <- function(x) tolower(gsub("[ _]", "", x))
df$tissue <- all_tissues[match(tissue_key(df$tissue), tissue_key(all_tissues))]
if (anyNA(df$tissue)) stop("Unrecognized tissue name in the cell-type summary.")

# Summary statistics and two-sided Wilcoxon signed-rank tests against zero.
tissue_stats <- df %>%
  group_by(tissue) %>%
  summarise(
    n = n(),
    p_value = if (all(relative_change == 0)) NA_real_ else wilcox.test(relative_change, mu = 0, exact = FALSE)$p.value,
    median = median(relative_change, na.rm = TRUE),
    mean = mean(relative_change, na.rm = TRUE),
    .groups = "drop"
  )

# Keep the original colour assigned to each tissue.
tissue_cols <- setNames(
  colorRampPalette(c("#67c4ae","#4a90d9","#f073ab","#f0a030","#7b68ee",
                     "#e05c5c","#90EE90","#C77CFF","#F8766D","#00BFC4",
                     "#A8A8A8","#228B22","#E69F00"))(length(all_tissues)),
  all_tissues
)

# Set TRUE to also export the original group overlays.
save_overlays <- FALSE
if (save_overlays) {
  library(patchwork)
  make_overlay <- function(tissue_vec, title_suffix) {
    df_g <- df %>% filter(tissue %in% tissue_vec) %>%
      mutate(tissue = factor(tissue, levels = tissue_vec))

    med_g <- tissue_stats %>%
      filter(tissue %in% tissue_vec) %>%
      mutate(tissue = factor(tissue, levels = tissue_vec))

    ggplot(df_g, aes(x = relative_change, fill = tissue, colour = tissue)) +
      geom_density(alpha = 0.25, linewidth = 0.6) +
      geom_vline(xintercept = 0, linetype = "dashed", colour = "grey40", linewidth = 0.8) +
      geom_vline(data = med_g, aes(xintercept = median, colour = tissue), linetype = "dashed", linewidth = 0.8, show.legend = FALSE) +
      scale_fill_manual(values   = tissue_cols[tissue_vec]) +
      scale_colour_manual(values = tissue_cols[tissue_vec]) +
      theme_bw() +
      theme(panel.border     = element_blank(), panel.grid.major = element_blank(), panel.grid.minor = element_blank(), axis.line        = element_line(colour = "black"), axis.text        = element_text(size = 11), axis.title       = element_text(size = 13), legend.title     = element_blank(), legend.text      = element_text(size = 9), legend.position  = "right") +
      labs(title    = paste("Relative change in fano factor —", title_suffix), subtitle = "(med_fano_intergenic - med_fano_control) / med_fano_control", x = "Relative change", y = "Density")
  }
  plots <- lapply(names(groups), function(g) make_overlay(groups[[g]], g))
  for (i in seq_along(groups)) ggsave(paste0("~/Downloads/relative_change_fano_overlay_", names(groups)[i], ".pdf"), plots[[i]], width = 10, height = 5)
  ggsave("~/Downloads/relative_change_fano_overlay_all_groups.pdf", wrap_plots(plots, ncol = 1), width = 10, height = 14)
}

# Figure 3C excludes head, which is shown separately in panel B.
tissue_order <- setdiff(all_tissues, "head")
missing_tissues <- setdiff(tissue_order, tissue_stats$tissue[tissue_stats$n >= 2])
if (length(missing_tissues)) stop("Insufficient cell types for ", paste(missing_tissues, collapse = ", "))
df <- df %>% filter(tissue %in% tissue_order) %>% mutate(tissue = factor(tissue, levels = tissue_order))
label_df <- tissue_stats %>% filter(tissue %in% tissue_order) %>%
  mutate(tissue = factor(tissue, levels = tissue_order), p_label = case_when(is.na(p_value) ~ "p = NA", p_value < 0.001 ~ "p < 0.001", TRUE ~ sprintf("p = %.4f", p_value)),
         label = paste0("median = ", round(median, 4), "\nmean = ", round(mean, 4), "\n", p_label))

# Share the x-axis across tissues and let each density have its own y-axis.
x_limits <- range(c(-0.05, 0.23, df$relative_change))
p_facet <- ggplot(df, aes(x = relative_change, fill = tissue)) +
  geom_density(alpha = 0.55, colour = NA) +
  geom_vline(xintercept = 0, linetype = "dashed", colour = "grey40", linewidth = 0.55) +
  geom_vline(data = label_df, aes(xintercept = median, colour = tissue), linewidth = 0.55, show.legend = FALSE) +
  geom_text(data = label_df, aes(x = Inf, y = Inf, label = label), hjust = 1.03, vjust = 1.15, size = 3.65, lineheight = 1.12, fontface = "italic", inherit.aes = FALSE) +
  scale_fill_manual(values = tissue_cols) + scale_colour_manual(values = tissue_cols) +
  scale_x_continuous(breaks = scales::breaks_width(0.05), labels = function(x) sprintf("%.2f", x), expand = expansion(mult = 0)) +
  scale_y_continuous(expand = expansion(mult = c(0, 0.015))) +
  coord_cartesian(xlim = x_limits) +
  facet_wrap(~ tissue, scales = "free_y", ncol = 4, labeller = labeller(tissue = function(x) gsub("_", " ", x))) +
  theme_classic(base_size = 12) +
  theme(axis.line = element_line(colour = "black", linewidth = 0.4), axis.text = element_text(size = 10.5, colour = "black"),
        axis.title = element_text(size = 16), strip.background = element_blank(), strip.text = element_text(size = 12.5, face = "bold"),
        panel.spacing = grid::unit(12, "pt"), legend.position = "none", plot.margin = margin(10, 12, 8, 8)) +
  labs(x = "Relative change in expression noise", y = "Density")

# Save panel C and the statistics for all 13 tissues, including head.
write.csv(tissue_stats, "~/Downloads/relative_change_fano_wilcox_pvalues.csv", row.names = FALSE)
ggsave("~/Downloads/relative_change_fano_facet.pdf", plot = p_facet, width = 14, height = 7.7, bg = "white")
