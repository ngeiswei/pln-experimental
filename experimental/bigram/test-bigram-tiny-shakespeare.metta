;; Run the PLN bigram experiment of bigram-tiny-shakespeare.metta and
;; show what it learned: the learned bigram table, a sample and the
;; knowledge base.
;;
;; The hyperparameters of the experiments are controlled directly from
;; bigram-tiny-shakespeare.metta.
;;
;; See viz_bigram.py for the recording of the table over training
;; passes (video and contact sheet).

!(import! &self ./bigram-tiny-shakespeare.metta)

;; The experiment
!(println! (TEXT-LENGTH (size-atom (tokens))))
!(println! (TEXT (text)))
!(println! (VOCAB-SIZE (size-atom (alphabet))))
!(println! (ALPHABET (alphabet)))

;; Tokens, val2idx mapping, prior rules and training data
!(setup)

;; ;; Show &kb before training
;; !(kb (get-atoms &kb))

;; Training
!(println! (TRAINING-PASSES (training-passes)))
!(train (training-passes))

;; ;; Show &kb after training
;; !(kb (get-atoms &kb))

;; The learned bigram table
!(show-table (alphabet))

;; Sample (sample-size) tokens, as in bigram.py
!(add-prompt)
!(bind! &sample (new-state (cons-atom (prompt) (generate (size-atom (tokens)) (sample-size)))))
!(println! (SAMPLE (join (get-state &sample))))

;; Show &kb after text generation
!(kb (get-atoms &kb))
