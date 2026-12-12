class Diagnosis < ApplicationRecord
  serialize :answers, coder: JSON
  serialize :result, coder: JSON

  # JSONから戻したデータはキーが文字列になるので、シンボルにそろえて返す
  def data
    @data ||= JSON.parse(result.to_json, symbolize_names: true)
  end

  def analyzer
    LifeSim::Analyzer.new(answers, seed)
  end
end
