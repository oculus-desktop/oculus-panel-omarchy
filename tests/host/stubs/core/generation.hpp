// What PanelIpc uses of Quickshell's generation, for testing it without building Quickshell
#pragma once

class EngineGeneration {
public:
	static EngineGeneration* findObjectGeneration(const void* /*object*/) { return nullptr; }
	static EngineGeneration* currentGeneration() { return current; }
	static inline EngineGeneration* current = nullptr;
};
