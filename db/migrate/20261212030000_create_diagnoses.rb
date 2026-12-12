class CreateDiagnoses < ActiveRecord::Migration[8.1]
  def change
    create_table :diagnoses do |t|
      t.text :answers, null: false
      t.integer :seed, null: false
      t.text :result
      t.timestamps
    end
  end
end
