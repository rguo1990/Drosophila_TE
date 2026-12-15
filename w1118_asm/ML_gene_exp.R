library(tidyverse)

# Input files
pagoda_folder <- "~/Downloads/PAGODA_correction/"
rnaseq_folder <- "~/Downloads/RNA-seq/"
pagoda_files <- list.files(pagoda_folder, pattern = "*.txt", full.names = TRUE)
print(pagoda_files)
pagoda_files_train <- pagoda_files[c(2, 4, 6, 10, 11, 12)]
pagoda_files_test <- pagoda_files[-c(2, 4, 6, 10, 11, 12)]
print(pagoda_files_train)
print(pagoda_files_test)

# Training data and RNA-seq labels
all_data_ranked <- lapply(pagoda_files_train, function(f) {
  tissue_name <- gsub(".txt", "", basename(f))
  pagoda_df <- read.csv(f, sep = "\t", header = TRUE)
  rnaseq_file <- file.path(rnaseq_folder, basename(f))
  if (file.exists(rnaseq_file)) {
    rnaseq_df <- read.csv(rnaseq_file, sep = "\t", header = TRUE)
    rnaseq_genes <- rnaseq_df$current_symbol
  } else {
    warning(paste("No matching RNA-seq file found for:", tissue_name))
    rnaseq_genes <- character(0)
  }
  pagoda_df[order(as.numeric(pagoda_df$mean)), ] %>% mutate(rank = 1:nrow(pagoda_df), in_tissue = gene %in% rnaseq_genes, tissue = tissue_name)
}) %>% bind_rows()

# Expression ranks by tissue
p <- ggplot(all_data_ranked, aes(x = rank, y = as.numeric(mean), color = in_tissue)) +
  geom_point(size = 0.3, alpha = 0.5) +
  scale_color_manual(values = c("FALSE" = "grey70", "TRUE" = "red"), labels = c("FALSE" = "Not in RNA-seq", "TRUE" = "In RNA-seq")) +
  facet_wrap(~ tissue, scales = "free") +
  xlab("Rank") + ylab("Gene Mean Expression") + ggtitle("Gene Mean Expression Rank Across Tissues") +
  theme_classic() +
  theme(plot.title = element_text(hjust = 0.5, face = "bold"), legend.title = element_text(face = "bold"),
    legend.text = element_text(size = 8), legend.position = "bottom", strip.text = element_text(size = 7, face = "bold"))
print(p)
ggsave("~/Documents/UCI/w1118/modEncode/six_tissues_expression_rank.pdf", p, width = 10, height = 8, dpi = 300)

library(caret)
library(randomForest)

# Test data
all_data_test <- lapply(pagoda_files_test, function(f) {
  tissue_name <- gsub(".txt", "", basename(f))
  pagoda_df <- read.csv(f, sep = "\t", header = TRUE)
  pagoda_df[order(as.numeric(pagoda_df$mean)), ] %>% mutate(rank = 1:nrow(pagoda_df), tissue = tissue_name)
}) %>% bind_rows()

# Prepare features
features <- c("mean", "fano")
X_train <- all_data_ranked %>% select(all_of(features)) %>% mutate(across(everything(), as.numeric))
y_train <- factor(all_data_ranked$in_tissue, levels = c(FALSE, TRUE))
X_test <- all_data_test %>% select(all_of(features)) %>% mutate(across(everything(), as.numeric))
table(y_train)

# Random forest with five-fold cross-validation and SMOTE
train_control <- trainControl(method = "cv", number = 5, sampling = "smote", classProbs = TRUE, summaryFunction = twoClassSummary, savePredictions = "final")
levels(y_train) <- c("NotInTissue", "InTissue")
set.seed(42)
rf_model <- train(x = X_train, y = y_train, method = "rf", metric = "ROC", trControl = train_control, importance = TRUE)
print(rf_model)

# Predict tissue membership
y_pred <- predict(rf_model, newdata = X_test)
y_pred_prob <- predict(rf_model, newdata = X_test, type = "prob")
all_data_test <- all_data_test %>% mutate(predicted_in_tissue = y_pred == "InTissue", predicted_prob_in_tissue = y_pred_prob$InTissue)

# Training confusion matrix and cross-validated ROC
y_train_pred <- predict(rf_model, newdata = X_train)
cm <- confusionMatrix(y_train_pred, y_train, positive = "InTissue")
print(cm)
library(pROC)
cv_preds <- rf_model$pred
roc_obj <- roc(as.numeric(cv_preds$obs == "InTissue"), cv_preds$InTissue)
auc_val <- auc(roc_obj)
cat("Cross-validated AUC:", round(auc_val, 4), "\n")
plot(roc_obj, main = paste("ROC Curve (CV) — AUC:", round(auc_val, 4)), col = "steelblue", lwd = 2)

# Feature importance
var_imp <- varImp(rf_model)
plot(var_imp, main = "Feature Importance")

# Predictions by tissue
p <- ggplot(all_data_test, aes(x = rank, y = as.numeric(mean), color = predicted_in_tissue)) +
  geom_point(size = 0.3, alpha = 0.5) +
  scale_color_manual(values = c("FALSE" = "grey70", "TRUE" = "red"), labels = c("FALSE" = "Predicted NOT in tissue", "TRUE" = "Predicted in tissue")) +
  facet_wrap(~ tissue, scales = "free") +
  xlab("Rank") + ylab("Gene Mean Expression") + ggtitle("Predicted In-Tissue Genes Across Test Tissues") +
  theme_classic() +
  theme(plot.title = element_text(hjust = 0.5, face = "bold"), legend.position = "bottom", strip.text = element_text(size = 7, face = "bold"))
print(p)

# Save predictions and gene lists
ggsave("~/Documents/UCI/w1118/modEncode/test_tissue_predictions.pdf", p, width = 10, height = 8, dpi = 300)
write.csv(all_data_test, "~/Documents/UCI/w1118/modEncode/test_predictions.csv", row.names = FALSE)
all_data_test %>% filter(predicted_in_tissue == TRUE) %>% group_by(tissue) %>%
  group_walk(~ write.table(.x$gene, file = paste0("~/Documents/UCI/w1118/modEncode/RNA-seq_gene_pred/", .y$tissue, ".txt"), sep = "\t", row.names = FALSE, quote = FALSE))
