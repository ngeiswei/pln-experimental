;; Record the learned bigram table after every training pass, for
;; viz_bigram.py.  Run `python3 viz_bigram.py` rather than this file
;; directly: the script runs it with --silent and parses its output.

!(import! &self ./bigram-tiny-shakespeare.metta)

;; Number of training passes to record, one frame per pass.  It
;; defaults to the experiment's (training-passes); override it here to
;; record more passes than the experiment trains by default.
(= (record-passes) (training-passes))

;; The character sequence and the vocabulary, so that the script can
;; label the table and compute the loss of the text under each pass
!(println! (Tokens: (tokens)))
!(println! (Alphabet: (alphabet)))

;; Populate the knowledge base, each row of &kb's table being the
;; prior Dirichlet of a bigram rule
!(setup)

;; The table with the priors only, then after each training pass
!(dump-table 0)
!(record-training 0 (record-passes))
