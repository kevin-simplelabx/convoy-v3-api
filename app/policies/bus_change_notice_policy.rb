# Bus Change Notices page (V4-E1): every company user reads the list; Send / Delay To / Don't Send follow the Scheduler move rule (any
# company user; a Convoy Admin sees the list without actions).
class BusChangeNoticePolicy < ApplicationPolicy
  def send_many? = write?
  def delay? = write?
  def drop? = write?
end
