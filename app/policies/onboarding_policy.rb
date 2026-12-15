# Onboarding (tour + Get Started checklist): any signed-in user reads it; the tour, Hide / Show are for company users
# (a Convoy Admin viewing a company changes nothing); the sample pay needs the hr permission.
class OnboardingPolicy < ApplicationPolicy
  def show? = true
  def tour_done? = write?
  def hide? = write?
  def reveal? = write?
  def pay_samples? = permitted?(:hr)
end
