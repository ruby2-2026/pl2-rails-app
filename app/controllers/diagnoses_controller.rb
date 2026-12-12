class DiagnosesController < ApplicationController
  layout "life"

  def new
    @answers = {}
    @missing = []
  end

  def create
    @answers = answer_params
    @missing = LifeSim::Questions::LIST.reject { |q| Array(@answers[q.key]).reject(&:blank?).any? }.map(&:key)
    if @missing.any?
      flash.now[:alert] = "まだ答えていない質問が#{@missing.size}問あります"
      render :new, status: :unprocessable_entity
      return
    end

    seed = rand(1..999_999)
    result = LifeSim::Analyzer.new(@answers, seed).call
    diagnosis = Diagnosis.create!(answers: @answers, seed: seed, result: result)
    redirect_to diagnosis_path(diagnosis)
  end

  def show
    @diagnosis = Diagnosis.find(params[:id])
    @r = @diagnosis.data
    @stats = @r[:stats]
    if params[:life].present?
      index = params[:life].to_i.clamp(0, LifeSim::Analyzer::RUNS - 1)
      raw = @diagnosis.analyzer.life_detail(index)
      @life = JSON.parse(raw.to_json, symbolize_names: true)
      @reincarnated = index
    else
      @life = @r[:life]
    end
  end

  # 転生ガチャ：1万通りのうちの別の人生をランダムに引く
  def reincarnate
    diagnosis = Diagnosis.find(params[:id])
    redirect_to diagnosis_path(diagnosis, life: rand(LifeSim::Analyzer::RUNS), anchor: "life")
  end

  def sources; end

  private

  def answer_params
    permitted = LifeSim::Questions::LIST.map { |q| q.multi ? { q.key => [] } : q.key }
    params.fetch(:answers, {}).permit(*permitted).to_h.transform_values do |v|
      v.is_a?(Array) ? v.reject(&:blank?) : v
    end
  end
end
