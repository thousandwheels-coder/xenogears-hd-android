#pragma once

#include <condition_variable>
#include <functional>
#include <mutex>
#include <thread>
#include <utility>

namespace Xeno
{
	/**
	 * One thread that does one piece of work at a time, given and waited for by its owner. It begins with the first work
	 * and is the same one until the owner goes: what a function keeps in thread_local variables lasts from one work to
	 * the next. What a work writes is seen by whoever has waited for it.
	 */
	class FBuildThread
	{
	public:
		FBuildThread() = default;
		FBuildThread(const FBuildThread&) = delete;
		FBuildThread& operator=(const FBuildThread&) = delete;

		~FBuildThread()
		{
			{
				const std::lock_guard<std::mutex> Guard(Lock);
				bStop = true;
			}
			Changed.notify_all();
			if (Worker.joinable())
			{
				Worker.join();
			}
		}

		/** Hands the work over, once the one before is done. */
		void Start(std::function<void()> InWork)
		{
			Wait();
			{
				const std::lock_guard<std::mutex> Guard(Lock);
				Work = std::move(InWork);
				bBusy = true;
			}
			if (!Worker.joinable())
			{
				Worker = std::thread([this]() { Run(); });
			}
			Changed.notify_all();
		}

		/** Returns once no work is under way. */
		void Wait()
		{
			std::unique_lock<std::mutex> Guard(Lock);
			Changed.wait(Guard, [this]() { return !bBusy; });
		}

		/** Whether a work is under way (never waits for it). */
		bool Busy()
		{
			const std::lock_guard<std::mutex> Guard(Lock);
			return bBusy;
		}

	private:
		void Run()
		{
			std::unique_lock<std::mutex> Guard(Lock);
			while (true)
			{
				// A work given is done even if the owner goes meanwhile.
				Changed.wait(Guard, [this]() { return bBusy || bStop; });
				if (!bBusy)
				{
					return;
				}
				Guard.unlock();
				Work();
				Guard.lock();
				bBusy = false;
				Changed.notify_all();
			}
		}

		std::mutex Lock;
		std::condition_variable Changed;
		std::function<void()> Work;
		bool bBusy = false, bStop = false;
		std::thread Worker;
	};
}
