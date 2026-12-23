extends RefCounted
## Loans. One at a time, three sizes, paid back in equal parts every day. The bank looks at what the lab earned lately.

const DAYS := 20
## How many days of income, and what the money costs on top. Even the large one takes less than half of the income back.
const SIZES := [{"name": "Small loan", "days": 2.5, "cost": 0.08}, {"name": "Medium loan", "days": 4.5, "cost": 0.14}, {"name": "Large loan", "days": 7.0, "cost": 0.22}]

var sim: RefCounted:
	get: return _owner.get_ref()
var _owner: WeakRef           ## weak, so the game can be freed

func _init(owner: RefCounted) -> void:
	_owner = weakref(owner)

func open() -> bool:
	return not sim.loan.is_empty()

## Nobody lends to a lab that has not shown anything yet.
func ready() -> bool:
	return sim.history.size() >= 5 and sim.average_day() > 0.0

func amount(size: int) -> float:
	var raw: float = maxf(sim.average_day(), 20.0) * SIZES[size].days * (0.6 + sim.reputation / 125.0)
	var step := pow(10.0, floorf(log(maxf(raw, 100.0)) / log(10.0)) - 1.0) * 5.0
	return maxf(50.0, snappedf(raw, step))

func total(size: int) -> float:
	return amount(size) * (1.0 + SIZES[size].cost)

func take(size: int) -> bool:
	if open() or not ready(): return false
	var sum := amount(size)
	sim.loan = {"left": total(size), "daily": total(size) / DAYS, "sum": sum}
	sim.money += sum
	sim.message.emit("The bank sends $%s. It wants $%s a day for %d days." % [sim.commas(sum), sim.commas(sim.loan.daily), DAYS], "good")
	sim.economy_changed.emit()
	return true

## Paying early saves half of the interest that is left.
func early_price() -> float:
	if not open(): return 0.0
	var share: float = 1.0 - sim.loan.sum / (sim.loan.daily * DAYS)
	return sim.loan.left * (1.0 - share * 0.5)

func pay_back() -> bool:
	if not open() or not sim._spend(early_price()): return false
	_done()
	return true

func daily() -> float:
	return minf(sim.loan.daily, sim.loan.left * 24.0) if open() else 0.0

func step(h: float) -> void:
	if not open(): return
	sim.loan.left -= sim.loan.daily / 24.0 * h
	if sim.loan.left <= 0.01: _done()

func _done() -> void:
	sim.loan = {}
	sim.stats.loans_paid = sim.stats.get("loans_paid", 0) + 1
	sim.reputation = minf(100.0, sim.reputation + 2.0)
	sim.message.emit("The loan is paid back. The bank sends a pen with its name on it.", "good")
	sim.economy_changed.emit()
