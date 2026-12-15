/-
Origon record sequence verifier, Lean 4. No external packages.

The two exports below are linked into the desktop app. Dart supplies the
physical slot, decoded event index, and results of the metadata and link checks.
The public-key, digest and timestamp implementations are outside this proof.
-/
namespace Origon

inductive Phase where
  | start | document | waiting | answered | invalid
  deriving DecidableEq, Repr
inductive Kind where
  | note | prompt | answer | unknown
  deriving DecidableEq, Repr
open Phase Kind

@[export origon_step]
def step (phase : Phase) (kind : Kind) (slot index : UInt64)
    (linked consistent : Bool) : Phase :=
  if slot == index && linked && consistent then
    match phase, kind with
    | start, note => document
    | start, prompt | answered, prompt => waiting
    | waiting, answer => answered
    | _, _ => invalid
  else invalid

@[export origon_accept]
def accepts : Phase → Bool
  | document | waiting | answered => true
  | _ => false

structure Event where
  kind : Kind
  slot : UInt64
  index : UInt64
  linked : Bool
  consistent : Bool

def consume (p : Phase) (e : Event) : Phase :=
  step p e.kind e.slot e.index e.linked e.consistent

def Intact (e : Event) : Prop :=
  e.index = e.slot ∧ e.linked = true ∧ e.consistent = true

-- A specification independent of the state machine: documents stand alone.
-- A chat starts with a prompt and alternates. A final unanswered prompt is legal.
inductive Chat : List Kind → Prop where
  | pending : Chat [prompt]
  | pair : Chat [prompt, answer]
  | more {ks} : Chat ks → Chat (prompt :: answer :: ks)

def Legal (ks : List Kind) : Prop := ks = [note] ∨ Chat ks

private theorem bad_stays_bad (es : List Event) :
    es.foldl consume invalid = invalid := by
  induction es with
  | nil => rfl
  | cons e es ih => simpa [consume, step] using ih

theorem all_links_intact (es : List Event) (p : Phase)
    (ok : accepts (es.foldl consume p) = true) :
    ∀ e ∈ es, Intact e := by
  induction es generalizing p with
  | nil => simp
  | cons e es ih =>
    have safe : Intact e := by
      apply Classical.byContradiction
      intro h
      have stop : consume p e = invalid := by
        unfold consume step
        split
        · rename_i cond
          simp only [Bool.and_eq_true, beq_iff_eq] at cond
          exact False.elim (h ⟨cond.1.1.symm, cond.1.2, cond.2⟩)
        · rfl
      simp [stop, bad_stays_bad, accepts] at ok
    exact List.forall_mem_cons.mpr ⟨safe, ih (consume p e) ok⟩

private def tailSpec (p : Phase) (ks : List Kind) : Prop :=
  match p with
  | start => Legal ks
  | document => ks = []
  | waiting => ks = [] ∨ ks = [answer] ∨ ∃ rest, ks = answer :: rest ∧ Chat rest
  | answered => ks = [] ∨ Chat ks
  | invalid => False

private theorem chat_cons (k : Kind) (ks : List Kind) :
    Chat (k :: ks) ↔ k = prompt ∧
      (ks = [] ∨ ks = [answer] ∨ ∃ rest, ks = answer :: rest ∧ Chat rest) := by
  constructor
  · intro h
    cases h with
    | pending => simp
    | pair => simp
    | more h => exact ⟨rfl, Or.inr (Or.inr ⟨_, rfl, h⟩)⟩
  · rintro ⟨rfl, rfl | rfl | ⟨rest, rfl, h⟩⟩
    · exact .pending
    · exact .pair
    · exact .more h

private theorem step_spec (p : Phase) (e : Event) (h : Intact e) (ks : List Kind) :
    tailSpec (consume p e) ks ↔ tailSpec p (e.kind :: ks) := by
  rcases e with ⟨k, s, i, link, same⟩
  simp only [Intact] at h
  rcases h with ⟨rfl, rfl, rfl⟩
  cases p <;> cases k <;> simp [consume, step, tailSpec, Legal, chat_cons]

private theorem grammar (es : List Event) (p : Phase) (h : ∀ e ∈ es, Intact e) :
    accepts (es.foldl consume p) = true ↔ tailSpec p (es.map Event.kind) := by
  induction es generalizing p with
  | nil =>
    have hn : ¬ Chat [] := by intro contra; cases contra
    cases p <;> simp [accepts, tailSpec, Legal, hn]
  | cons e es ih =>
    obtain ⟨first, rest⟩ := List.forall_mem_cons.mp h
    rw [List.foldl_cons, List.map_cons, ih _ rest, step_spec _ _ first]

-- Sound AND complete for any length. Even if a valid suffix follows a bad
-- event, it cannot change a rejection into acceptance.
theorem correct (es : List Event) :
    accepts (es.foldl consume start) = true ↔
    (∀ e ∈ es, Intact e) ∧ Legal (es.map Event.kind) := by
  constructor
  · intro ok
    have intact := all_links_intact es start ok
    exact ⟨intact, (grammar es start intact).mp ok⟩
  · rintro ⟨h, valid⟩
    exact (grammar es start h).mpr valid

#print axioms correct
end Origon
